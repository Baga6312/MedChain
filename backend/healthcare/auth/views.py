import hashlib
import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth import authenticate, get_user_model
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError
from django.db import transaction
from django.utils import timezone
from rest_framework import permissions, status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.views import APIView

from ..models import Patient, SessionToken, UserProfile


def _issue_token(user):
    raw_token = secrets.token_urlsafe(32)
    SessionToken.objects.create(
        token_hash=hashlib.sha256(raw_token.encode("utf-8")).hexdigest(),
        user=user,
        expires_at=timezone.now()
        + timedelta(seconds=settings.SESSION_TOKEN_LIFETIME_SECONDS),
    )
    return raw_token


def _error(detail, status_code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": detail}, status=status_code)


def _ensure_role_record(user):
    profile, profile_created = UserProfile.objects.get_or_create(
        user=user,
        defaults={"role": UserProfile.Role.PATIENT},
    )
    if profile_created or profile.role == UserProfile.Role.PATIENT:
        Patient.objects.get_or_create(
            user=user,
            defaults={
                "name": f"{user.first_name} {user.last_name}".strip()
                or user.email
                or user.username,
                "phone": profile.phone,
            },
        )


class PublicAPIView(APIView):
    """Open endpoints: no token required, no session/CSRF authentication."""

    authentication_classes = []
    permission_classes = [permissions.AllowAny]

    def get_data(self, request):
        data = request.data
        return data if hasattr(data, "get") else {}


class RegisterView(PublicAPIView):
    def post(self, request):
        data = self.get_data(request)
        email = str(data.get("email", "")).strip().lower()
        password_value = data.get("password", "")
        if not email or not password_value:
            return _error("Email and password are required.")

        User = get_user_model()
        if User.objects.filter(username=email).exists() or User.objects.filter(email=email).exists():
            return _error("An account with this email already exists.")

        user = User(
            username=email,
            email=email,
            first_name=str(data.get("first_name", "")).strip(),
            last_name=str(data.get("last_name", "")).strip(),
        )
        try:
            validate_password(password_value, user)
        except ValidationError as error:
            return _error({"password": list(error.messages)})

        with transaction.atomic():
            user.set_password(password_value)
            user.save()
            UserProfile.objects.create(
                user=user,
                phone=str(data.get("phone", "")).strip(),
                address=str(data.get("address", "")).strip(),
            )
            Patient.objects.create(
                user=user,
                name=f"{user.first_name} {user.last_name}".strip() or email,
                phone=str(data.get("phone", "")).strip(),
            )

        return Response(
            {"detail": "Account created successfully."},
            status=status.HTTP_201_CREATED,
        )


class LoginView(PublicAPIView):
    def post(self, request):
        data = self.get_data(request)
        email = str(data.get("email", "")).strip().lower()
        password_value = data.get("password", "")
        user = authenticate(request, username=email, password=password_value)
        if user is None or not user.is_active:
            return _error("Invalid email or password.", status.HTTP_401_UNAUTHORIZED)

        _ensure_role_record(user)
        return Response({"access": _issue_token(user)})


class GoogleMobileLoginView(PublicAPIView):
    def post(self, request):
        data = self.get_data(request)
        id_token_value = data.get("id_token")
        if not isinstance(id_token_value, str) or not id_token_value:
            return _error("A Google ID token is required.")

        from google.auth.transport import requests
        from google.oauth2 import id_token

        try:
            claims = id_token.verify_oauth2_token(
                id_token_value,
                requests.Request(),
                settings.GOOGLE_OAUTH_CLIENT_ID,
            )
        except ValueError:
            return _error("Google identity verification failed.", status.HTTP_401_UNAUTHORIZED)

        email = claims.get("email")
        if not email or not claims.get("email_verified"):
            return _error("A verified Google email is required.", status.HTTP_401_UNAUTHORIZED)

        User = get_user_model()
        user, created = User.objects.get_or_create(
            username=email,
            defaults={
                "email": email,
                "first_name": claims.get("given_name", ""),
                "last_name": claims.get("family_name", ""),
            },
        )
        if created:
            user.set_unusable_password()
            user.save(update_fields=["password"])

        _ensure_role_record(user)
        from .oauth import _save_google_avatar

        _save_google_avatar(user, claims.get("picture"))
        return Response({"access": _issue_token(user)})


def _user_data(user):
    _ensure_role_record(user)
    profile = user.profile
    return {
        "id": user.id,
        "username": user.username,
        "email": user.email,
        "first_name": user.first_name,
        "last_name": user.last_name,
        "is_staff": user.is_staff,
        "role": profile.role,
        "phone": profile.phone,
        "address": profile.address,
        "avatar_url": profile.avatar.url if profile.avatar else "",
    }


class CurrentUserView(APIView):
    """GET /api/auth/me/ : the logged-in user and their profile."""

    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        return Response(_user_data(request.user))


class UpdateProfileView(APIView):
    """PATCH/PUT /api/auth/profile/ : update name, phone, address, avatar."""

    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser, MultiPartParser, FormParser]

    def _update(self, request):
        user = request.user
        _ensure_role_record(user)
        profile = user.profile
        data = request.data

        for field in ("first_name", "last_name"):
            if field in data:
                setattr(user, field, str(data.get(field, "")).strip())
        for field in ("phone", "address"):
            if field in data:
                setattr(profile, field, str(data.get(field, "")).strip())
        if "avatar" in request.FILES:
            profile.avatar = request.FILES["avatar"]

        with transaction.atomic():
            user.save()
            profile.save()
        return Response(_user_data(user))

    def patch(self, request):
        return self._update(request)

    def put(self, request):
        return self._update(request)