from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("healthcare", "0017_appointment_cancelled_status"),
    ]

    operations = [
        migrations.AddField(
            model_name="doctor",
            name="phone",
            field=models.CharField(blank=True, max_length=20),
        ),
    ]
