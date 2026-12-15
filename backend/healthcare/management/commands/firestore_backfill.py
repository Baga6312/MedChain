from django.core.management.base import BaseCommand

from healthcare.firestore_sync import backfill_all


class Command(BaseCommand):
    help = "Backfill PostgreSQL data to Firestore"

    def handle(self, *args, **kwargs):
        backfill_all()
        self.stdout.write(self.style.SUCCESS("Firestore backfill complete."))
