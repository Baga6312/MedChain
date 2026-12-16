import os
from functools import lru_cache


def _enabled():
    return os.environ.get("FIREBASE_SYNC_ENABLED") == "true" and bool(os.environ.get("FIREBASE_ADMIN_CREDENTIALS"))


@lru_cache(maxsize=1)
def _db():
    if not _enabled():
        return None
    import firebase_admin
    from firebase_admin import credentials, firestore

    cred_path = os.environ["FIREBASE_ADMIN_CREDENTIALS"]
    if not firebase_admin._apps:
        firebase_admin.initialize_app(credentials.Certificate(cred_path))
    return firestore.client()


def _clean(value):
    if hasattr(value, "isoformat"):
        return value.isoformat()
    if isinstance(value, dict):
        return {k: _clean(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_clean(v) for v in value]
    return value


def upsert(collection, doc_id, data):
    db = _db()
    if db is None:
        return
    db.collection(collection).document(str(doc_id)).set(_clean(data), merge=True)


def delete_doc(collection, doc_id):
    db = _db()
    if db is None:
        return
    db.collection(collection).document(str(doc_id)).delete()


def _user_data(user):
    if not user:
        return None
    profile = getattr(user, "profile", None)
    return {
        "id": user.id,
        "email": user.email,
        "username": user.username,
        "first_name": user.first_name,
        "last_name": user.last_name,
        "is_active": user.is_active,
        "role": getattr(profile, "role", ""),
        "phone": getattr(profile, "phone", ""),
        "address": getattr(profile, "address", ""),
        "avatar": profile.avatar.url if getattr(profile, "avatar", None) else "",
    }


def sync_user(user):
    upsert("users_sync", user.id, _user_data(user))


def sync_profile(profile):
    upsert("profiles", profile.id, {
        "id": profile.id,
        "user_id": profile.user_id,
        "role": profile.role,
        "phone": profile.phone,
        "address": profile.address,
        "avatar": profile.avatar.url if profile.avatar else "",
        "created_at": profile.created_at,
    })
    if profile.user_id:
        sync_user(profile.user)


def sync_doctor(obj):
    upsert("doctors", obj.id, {
        "id": obj.id, "user_id": obj.user_id, "name": obj.name, "specialty": obj.specialty, "phone": obj.phone,
    })


def sync_patient(obj):
    upsert("patients", obj.id, {
        "id": obj.id, "user_id": obj.user_id, "name": obj.name, "birth_date": obj.birth_date, "phone": obj.phone,
    })


def sync_appointment(obj):
    upsert("appointments", obj.id, {
        "id": obj.id,
        "patient_id": obj.patient_id,
        "doctor_id": obj.doctor_id,
        "treatment_episode_id": obj.treatment_episode_id,
        "date": obj.date,
        "notes": obj.notes,
        "status": obj.status,
    })


def sync_medical_record(obj):
    upsert("medical_records", obj.id, {
        "id": obj.id,
        "patient_id": obj.patient_id,
        "treatment_episode_id": obj.treatment_episode_id,
        "title": obj.title,
        "content": obj.content,
        "created_at": obj.created_at,
        "updated_at": obj.updated_at,
    })


def sync_treatment_episode(obj):
    upsert("treatment_episodes", obj.id, {
        "id": obj.id,
        "patient_id": obj.patient_id,
        "doctor_id": obj.doctor_id,
        "status": obj.status,
        "reason": obj.reason,
        "notes": obj.notes,
        "started_at": obj.started_at,
        "abandoned_at": obj.abandoned_at,
        "completed_at": obj.completed_at,
        "created_at": obj.created_at,
    })


def backfill_all():
    from django.contrib.auth import get_user_model
    from .models import UserProfile, Doctor, Patient, Appointment, MedicalRecord, TreatmentEpisode

    User = get_user_model()
    for u in User.objects.select_related("profile").all():
        sync_user(u)
    for obj in UserProfile.objects.select_related("user").all():
        sync_profile(obj)
    for obj in Doctor.objects.all():
        sync_doctor(obj)
    for obj in Patient.objects.all():
        sync_patient(obj)
    for obj in Appointment.objects.all():
        sync_appointment(obj)
    for obj in MedicalRecord.objects.all():
        sync_medical_record(obj)
    for obj in TreatmentEpisode.objects.all():
        sync_treatment_episode(obj)
