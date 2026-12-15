import logging

from django.db import transaction
from django.db.models.signals import post_save
from django.dispatch import receiver

from .blockchain import anchoring, chain
from .models import TreatmentEvent

log = logging.getLogger(__name__)


def _anchor(event_pk):
    try:
        ev = TreatmentEvent.objects.select_related("block", "treatment_episode").get(pk=event_pk)
        anchoring.anchor_head(ev.treatment_episode, ev.block.chain)
    except Exception:  # never break event creation because the chain service is down
        log.exception("anchoring failed")


@receiver(post_save, sender=TreatmentEvent)
def record_event_on_chain(sender, instance, created, raw=False, **kwargs):
    if created and not raw:
        chain.append_event(instance)
        if anchoring._is_contract_mode():
            # Sepolia receipt waits are ~12 s; anchoring runs via recover_anchors
            # (startup + scheduled job), never on the request thread.
            return
        transaction.on_commit(lambda: _anchor(instance.pk))
from django.db.models.signals import post_delete
from django.contrib.auth import get_user_model

from .models import UserProfile, Doctor, Patient, Appointment, MedicalRecord, TreatmentEpisode
from . import firestore_sync


def _safe(fn, *args):
    try:
        fn(*args)
    except Exception:
        log.exception("firestore sync failed")


@receiver(post_save, sender=get_user_model())
def sync_user_save(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.sync_user, instance))


@receiver(post_save, sender=UserProfile)
def sync_profile_save(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.sync_profile, instance))


@receiver(post_save, sender=Doctor)
def sync_doctor_save(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.sync_doctor, instance))


@receiver(post_delete, sender=Doctor)
def sync_doctor_delete(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.delete_doc, "doctors", instance.pk))


@receiver(post_save, sender=Patient)
def sync_patient_save(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.sync_patient, instance))


@receiver(post_delete, sender=Patient)
def sync_patient_delete(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.delete_doc, "patients", instance.pk))


@receiver(post_save, sender=Appointment)
def sync_appointment_save(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.sync_appointment, instance))


@receiver(post_delete, sender=Appointment)
def sync_appointment_delete(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.delete_doc, "appointments", instance.pk))


@receiver(post_save, sender=MedicalRecord)
def sync_medical_record_save(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.sync_medical_record, instance))


@receiver(post_delete, sender=MedicalRecord)
def sync_medical_record_delete(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.delete_doc, "medical_records", instance.pk))


@receiver(post_save, sender=TreatmentEpisode)
def sync_treatment_episode_save(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.sync_treatment_episode, instance))


@receiver(post_delete, sender=TreatmentEpisode)
def sync_treatment_episode_delete(sender, instance, **kwargs):
    transaction.on_commit(lambda: _safe(firestore_sync.delete_doc, "treatment_episodes", instance.pk))
