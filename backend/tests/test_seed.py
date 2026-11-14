from app.modules.categories.seed import DEFAULT_COMMON_CATEGORIES, seed_common_categories


def test_seed_is_idempotent(session_factory) -> None:
    with session_factory() as db:
        first = seed_common_categories(db)
        second = seed_common_categories(db)
    assert first == len(DEFAULT_COMMON_CATEGORIES)
    assert second == 0


def test_default_codes_are_unique() -> None:
    codes = [c["code"] for c in DEFAULT_COMMON_CATEGORIES]
    assert len(codes) == len(set(codes))
