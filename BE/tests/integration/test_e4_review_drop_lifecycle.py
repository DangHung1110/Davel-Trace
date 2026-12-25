"""Real solver through both HTTP boundaries; only catalog/weather/auth are fixtures."""
from datetime import time

import pytest
from fastapi.testclient import TestClient

from BE.app.main import app
from BE.app.db.models import TripModel
from BE.app.db.session import session_scope
from BE.app.modules.identity.dependencies import current_principal
from BE.app.modules.planning_lifecycle import service
from BE.app.routers import itinerary
from BE.app.services import trip_ctx
from BE.tests.contract.test_planning_lifecycle_api import lifecycle
from BE.tests.unit.test_template_wiring import POIS, CELLS, _trip


@pytest.mark.parametrize('pid,profile', [
    ('beach1', {'party_type': 'solo', 'pace': 2, 'fitness': 2, 'must_avoid': ['beach']}),
    ('bar1', {'party_type': 'family', 'pace': 2, 'fitness': 2}),
])
def test_dropped_must_returns_truthful_partial_through_both_http_apis(lifecycle, monkeypatch, pid, profile):
    original, owner, _, trip_id, url = lifecycle
    monkeypatch.setenv('DAVEL_OBJECTIVE', 'v2_candidate_e4')
    monkeypatch.setattr(service, 'get_settings', lambda: original.settings)
    monkeypatch.setattr(itinerary, 'get_settings', lambda: original.settings)
    monkeypatch.setattr(itinerary.retrieval_svc, 'load_pois_json', lambda *a: POIS)
    monkeypatch.setattr(itinerary.matrix_svc, 'load_cells', lambda *a: CELLS)
    monkeypatch.setattr(trip_ctx.weather_svc, 'fetch_forecast', lambda *a, **kw: None)
    with session_scope(url) as session:
        trip = session.get(TripModel, trip_id)
        trip.profile_snapshot = profile
        trip.day_start, trip.day_end = time(18), time(21)
    previous = dict(app.dependency_overrides)
    app.dependency_overrides[current_principal] = lambda: owner
    try:
        with TestClient(app) as client:
            direct = client.post('/v1/itinerary', json={
                'trip': _trip('18:00', '21:00', must_visit=[pid], profile=profile),
                'profiles': ['balanced'],
            })
            assert direct.status_code == 200
            durable = client.post(f'/v1/trips/{trip_id}/planning-requests',
                headers={'Idempotency-Key': 'real-dropped-must'},
                json={'target_count': 1, 'constraint_overrides': {'must_visit': [pid]}})
            assert durable.status_code == 201, durable.text
        assert durable.json()['returned_count'] == 1
        for plan in [*direct.json()['plans'], durable.json()['alternatives'][0]['plan']]:
            assert plan['activities']
            assert pid not in {a['poi_id'] for a in plan['activities']}
            # The warning-only policy on main stays intact; missing intent is explicit.
            assert plan['passed'] is True
            assert plan['constraint_status']['HCS'] == 1
            assert plan['scores']['gate'] is True
            assert any('khong dua vao lich' in w for w in plan['warnings'])
            assert plan['request_complete'] is False
        assert durable.json()['alternatives'][0]['gate']['passed'] is True
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(previous)
