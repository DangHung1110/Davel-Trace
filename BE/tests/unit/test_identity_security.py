from __future__ import annotations

import pytest

from BE.app.modules.identity.security import (
    hash_password,
    new_secret,
    normalize_email,
    secret_hash,
    validate_password,
    verify_password,
)
from datetime import datetime, timezone
from types import SimpleNamespace
from uuid import uuid4

from BE.app.modules.identity.domain import (
    Principal,
    format_device_label,
    normalize_client_ip,
    session_public,
    split_device_label,
)


def test_email_normalization_is_case_insensitive() -> None:
    assert normalize_email("  Demo.User@Example.COM ") == "demo.user@example.com"


@pytest.mark.parametrize("value", ["missing-at", "a@b", "a b@example.com"])
def test_invalid_email_is_rejected(value: str) -> None:
    with pytest.raises(ValueError):
        normalize_email(value)


def test_argon2_password_hash_is_one_way_and_salted() -> None:
    first = hash_password("TravelDemo123")
    second = hash_password("TravelDemo123")
    assert first != second
    assert "TravelDemo123" not in first
    assert verify_password("TravelDemo123", first)
    assert not verify_password("wrong-password", first)


@pytest.mark.parametrize("value", ["short1", "onlyletterslong", "12345678901"])
def test_password_policy(value: str) -> None:
    with pytest.raises(ValueError):
        validate_password(value)


def test_opaque_secrets_are_random_and_only_hashes_compare() -> None:
    first, second = new_secret(), new_secret()
    assert first != second
    assert len(first) >= 40
    assert secret_hash(first) == secret_hash(first)
    assert secret_hash(first) != secret_hash(second)
    assert first not in secret_hash(first)


def test_principal_role_policy_denies_by_default() -> None:
    principal = Principal(uuid4(), uuid4(), frozenset({"traveler"}), "test-correlation")
    assert principal.requires("traveler") is principal
    with pytest.raises(PermissionError):
        principal.requires("administrator")


def test_client_ip_normalization_and_device_label_roundtrip() -> None:
    assert normalize_client_ip("113.161.42.10, 10.0.0.1") == "113.161.42.10"
    assert normalize_client_ip("::1") == "127.0.0.1"
    assert normalize_client_ip("testclient") is None
    assert normalize_client_ip("") is None

    formatted = format_device_label("Davel Trace Web", "113.161.42.10, 10.0.0.1")
    assert formatted == "Davel Trace Web · IP 113.161.42.10"
    assert format_device_label(formatted, "113.161.42.10") == formatted
    assert split_device_label(formatted) == ("Davel Trace Web", "113.161.42.10")
    assert split_device_label("Trình duyệt") == ("Trình duyệt", None)

    long_formatted = format_device_label("A" * 130, "2001:db8::1")
    assert len(long_formatted) <= 120
    assert long_formatted.endswith(" · IP 2001:db8::1")

    now = datetime(2026, 12, 30, 6, 30, tzinfo=timezone.utc)
    fake = SimpleNamespace(
        session_id=uuid4(),
        device_label=formatted,
        client_kind="web",
        created_at=now,
        last_seen_at=now,
        refresh_expires_at=now,
    )
    pub = session_public(fake, current=True)
    assert pub["device_name"] == "Davel Trace Web"
    assert pub["ip_address"] == "113.161.42.10"
    assert pub["device_label"] == formatted
    assert pub["current"] is True
