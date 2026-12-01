from django.urls import path

from .auth.oauth import google_callback, google_login
from .auth.views import CurrentUserView, GoogleMobileLoginView, LoginView, RegisterView, UpdateProfileView
from .views import (
    AppointmentViewSet,
    DoctorViewSet,
    MedicalRecordViewSet,
    PatientViewSet,
    TreatmentEpisodeViewSet,
    TreatmentEventListView,
    TreatmentIntegrityView,
    TreatmentPhaseDetailView,
    TreatmentPhaseListView,
    TreatmentTimelineView,
)

doctor_list = DoctorViewSet.as_view({
    "get": "list",
    "post": "create",
})
doctor_detail = DoctorViewSet.as_view({
    "get": "retrieve",
    "put": "update",
    "patch": "partial_update",
    "delete": "destroy",
})

patient_list = PatientViewSet.as_view({
    "get": "list",
    "post": "create",
})
patient_detail = PatientViewSet.as_view({
    "get": "retrieve",
    "put": "update",
    "patch": "partial_update",
    "delete": "destroy",
})

appointment_list = AppointmentViewSet.as_view({
    "get": "list",
    "post": "create",
})
appointment_detail = AppointmentViewSet.as_view({
    "get": "retrieve",
    "put": "update",
    "patch": "partial_update",
    "delete": "destroy",
})

record_list = MedicalRecordViewSet.as_view({
    "get": "list",
    "post": "create",
})
record_detail = MedicalRecordViewSet.as_view({
    "get": "retrieve",
    "put": "update",
    "patch": "partial_update",
    "delete": "destroy",
})

treatment_episode_list = TreatmentEpisodeViewSet.as_view({
    "get": "list",
    "post": "create",
})
treatment_episode_detail = TreatmentEpisodeViewSet.as_view({
    "get": "retrieve",
    "patch": "partial_update",
    "delete": "destroy",
})

urlpatterns = [
    path("auth/login/", LoginView.as_view(), name="login"),
    path("auth/register/", RegisterView.as_view(), name="register"),
    path("auth/google/mobile/", GoogleMobileLoginView.as_view(), name="google-mobile-login"),
    path("auth/google/login/", google_login, name="google-login"),
    path("auth/me/", CurrentUserView.as_view(), name="current-user"),
    path("auth/profile/", UpdateProfileView.as_view(), name="update-profile"),
    path("auth/google/callback/", google_callback, name="google-callback"),
    path("appointments/", appointment_list, name="appointment-list"),
    path("appointments/<int:pk>/", appointment_detail, name="appointment-detail"),
    path("patients/", patient_list, name="patient-list"),
    path("patients/<int:pk>/", patient_detail, name="patient-detail"),
    path("doctors/", doctor_list, name="doctor-list"),
    path("doctors/<int:pk>/", doctor_detail, name="doctor-detail"),
    path("medical-records/", record_list, name="medical-record-list"),
    path("medical-records/<int:pk>/", record_detail, name="medical-record-detail"),
    path("treatment-episodes/", treatment_episode_list, name="treatment-episode-list"),
    path(
        "treatment-episodes/<int:pk>/",
        treatment_episode_detail,
        name="treatment-episode-detail",
    ),
    path(
        "treatment-episodes/<int:episode_id>/timeline/",
        TreatmentTimelineView.as_view(),
        name="treatment-timeline",
    ),
    path(
        "treatment-episodes/<int:episode_id>/integrity/",
        TreatmentIntegrityView.as_view(),
        name="treatment-integrity",
    ),
    path(
        "treatment-episodes/<int:episode_id>/phases/",
        TreatmentPhaseListView.as_view(),
        name="treatment-phase-list",
    ),
    path(
        "treatment-episodes/<int:episode_id>/phases/<int:phase_id>/",
        TreatmentPhaseDetailView.as_view(),
        name="treatment-phase-detail",
    ),
    path(
        "treatment-episodes/<int:episode_id>/events/",
        TreatmentEventListView.as_view(),
        name="treatment-event-list",
    ),
]