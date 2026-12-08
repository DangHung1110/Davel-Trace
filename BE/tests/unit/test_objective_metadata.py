import hashlib
from pathlib import Path
from fastapi.testclient import TestClient
from BE.app.main import app
from BE.app import main


def test_health_and_ready_expose_active_objective(monkeypatch):
    monkeypatch.setenv('DAVEL_OBJECTIVE','v2_candidate_e4')
    monkeypatch.setattr(main,'build_readiness',lambda *a,**kw:{'status':'ready'})
    expected={'mode':'v2_candidate_e4','weights_sha256':hashlib.sha256(
        Path('BE/app/services/objective_weights/v2_candidate_e4.json').read_bytes()).hexdigest()[:12]}
    client=TestClient(app)
    assert client.get('/v1/health').json()['objective']==expected
    assert client.get('/v1/ready').json()['objective']==expected
