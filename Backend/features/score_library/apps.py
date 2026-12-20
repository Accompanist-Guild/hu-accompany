from django.apps import AppConfig


class ScoresConfig(AppConfig):
    default_auto_field = "django.db.models.BigAutoField"
    name = "features.score_library"
    # The label the migrations were applied under (and the table prefix: scores_score), kept
    # so moving the folder from scores/ doesn't orphan them.
    label = "scores"
