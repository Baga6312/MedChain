from django.conf import settings
from django.contrib.auth import get_user_model
from rest_framework.test import APIRequestFactory, APITestCase, force_authenticate

from ..auth.views import CurrentUserView
from ..models import UserProfile


class CurrentUserAvatarTests(APITestCase):
    def test_profile_avatar_uses_frontend_avatar_url_field(self):
        user_model = get_user_model()
        user = user_model.objects.create_user(
            username="avatar@test.local",
            email="avatar@test.local",
            password="Pass12345!x",
        )
        UserProfile.objects.create(user=user, avatar="avatars/profile.png")

        request = APIRequestFactory().get("/api/auth/me/")
        force_authenticate(request, user=user)
        response = CurrentUserView.as_view()(request)

        self.assertEqual(
            response.data["avatar_url"],
            f"{settings.MEDIA_URL}avatars/profile.png",
        )
        self.assertNotIn("avatar", response.data)
