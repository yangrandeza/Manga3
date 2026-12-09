"""O filtro de conteúdo do perfil vale mais do que o que o app pede."""

RATINGS = ("safe", "suggestive", "erotica", "pornographic")


def resolve_content_filter(stored_ratings, stored_excluded, requested_ratings, requested_excluded, default_ratings):
    stored = [item for item in (stored_ratings or []) if item in RATINGS]
    requested = [item for item in (requested_ratings or []) if item in RATINGS]
    if stored and requested:
        chosen = [item for item in stored if item in requested] or list(stored)
    elif stored:
        chosen = list(stored)
    elif requested:
        chosen = list(requested)
    else:
        chosen = [item for item in (default_ratings or []) if item in RATINGS] or ["safe", "suggestive"]
    excluded = []
    for item in list(stored_excluded or []) + list(requested_excluded or []):
        text = str(item or "").strip()
        if text and text not in excluded:
            excluded.append(text)
    return chosen, excluded
