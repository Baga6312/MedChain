from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("healthcare", "0015_anchor_method"),
    ]

    operations = [
        migrations.AddField(
            model_name="anchor",
            name="active",
            field=models.BooleanField(default=True),
        ),
    ]
