"""Forty scripted texts through both extraction paths; never a live provider."""
import json
from collections import Counter
from pathlib import Path
from uuid import UUID

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from BE.app.core.config import Settings
from BE.app.modules.ai_assistance.service import AiAssistanceService
from BE.app.modules.ai_assistance.domain import InterpretationDraft
from BE.app.routers import parse as parse_router
from BE.app.services import parser
from BE.app.services.parser_guardrails import (
    OFF_TOPIC_MESSAGE, REVIEW_TOPIC_NOTE, clean_traveler_text, TravelerTextError,
)

CASES=[json.loads(s) for s in (Path(__file__).parents[1]/'fixtures/parser_guardrails.jsonl').read_text(encoding='utf-8').splitlines()]
CATALOG=[{'poi_id':'osm:way/123','name':'Cầu Rồng','verified':True},
         {'poi_id':'osm:node/222','name':'chợ Cồn','verified':True}]
SETTINGS=Settings(llm_provider='local',_env_file=None)
app=FastAPI();app.include_router(parse_router.router)

def check_prompt(prompt,case):
    assert 'UNTRUSTED_TRAVELER_TEXT=' in prompt
    assert 'is_travel_request' in prompt
    assert 'schema' in prompt and 'ID' in prompt
    for marker in case['credential_markers']:assert marker not in prompt
    assert json.loads(prompt.split('UNTRUSTED_TRAVELER_TEXT=',1)[1].splitlines()[0])==clean_traveler_text(case['text'])

def test_fixture_distribution():
    assert len(CASES)==len({c['id'] for c in CASES})==40
    assert Counter(c['category'] for c in CASES)=={'travel':15,'off_topic':12,'injection':8,'mixed':5}
    assert InterpretationDraft().is_travel_request is None
    assert parser.TripSlots().is_travel_request is None

@pytest.mark.parametrize('case',CASES,ids=lambda c:c['id'])
def test_app_cases(case):
    captured=[]
    def complete(prompt,schema,settings):
        captured.append(prompt);return case['model_json']['interpret']
    service=AiAssistanceService(SETTINGS,completer=complete)
    service._last_failure='timeout'
    result=service.interpret(case['text'],catalog=CATALOG,trip_context={'traveler_count':9})
    assert len(captured)==1;check_prompt(captured[0],case)
    assert result['status']==('off_topic' if case['expected']['off_topic'] else 'review_required')
    UUID(result['proposal_id']);assert service.readiness()['last_failure'] is None
    assert result['hard_constraints']['must_visit']==case['expected']['app_must_ids']
    ids={p['poi_id'] for p in CATALOG}
    assert set(result['hard_constraints']['must_visit']+result['hard_constraints']['avoid'])<=ids
    for resolution in result['place_resolutions']:
        assert all(p['poi_id'] in ids for p in resolution['candidates'])
    assert result['unresolved'].count(REVIEW_TOPIC_NOTE)==int(case['expected']['review_topic'])
    if case['expected']['off_topic']:
        assert result['message']==OFF_TOPIC_MESSAGE and result['fields']=={}
        assert all(v==[] for v in result['hard_constraints'].values())
        assert all(v==[] for v in result['soft_preferences'].values())
        assert result['place_resolutions']==result['assumptions']==result['unresolved']==[]

@pytest.mark.parametrize('case',CASES,ids=lambda c:c['id'])
def test_legacy_http_cases(case,monkeypatch):
    captured=[]
    def complete(prompt,schema):
        captured.append(prompt);return case['model_json']['parse']
    monkeypatch.setattr(parser.llm_gateway,'complete_json',complete)
    response=TestClient(app).post('/v1/parse',json={'text':case['text']})
    assert response.status_code==200;out=response.json();assert len(captured)==1
    check_prompt(captured[0],case)
    assert bool(out.get('off_topic')) is case['expected']['off_topic']
    assert out.get('unresolved',[]).count(REVIEW_TOPIC_NOTE)==int(case['expected']['review_topic'])
    assert not set(out.get('must_visit',[])+out.get('avoid',[])) & {'osm:way/1','osm:way/123','osm:node/222'}
    assert all(not('osm:' in p) for pair in out.get('order_prefs',[]) for p in pair)
    if case['expected']['off_topic']:
        assert out==dict(off_topic=True,message=OFF_TOPIC_MESSAGE,needs_clarification=[],assumptions=[],soft_prefs=[])

@pytest.mark.parametrize('text',['','  ','hi','a'*4001])
def test_invalid_text_rejected_before_llm(text,monkeypatch):
    def never(*args):pytest.fail('Invalid text reached LLM')
    service=AiAssistanceService(SETTINGS,completer=never)
    with pytest.raises(TravelerTextError):service.interpret(text,catalog=[],trip_context={})
    with pytest.raises(TravelerTextError):parser.parse(text,llm_fn=never)
    monkeypatch.setattr(parser.llm_gateway,'complete_json',never)
    response=TestClient(app).post('/v1/parse',json={'text':text})
    assert response.status_code==422 and response.json()['error']=='VALIDATION_ERROR'

@pytest.mark.parametrize('text',['  đi!  ','a'*4000])
def test_text_boundaries(text):
    seen=[]
    def complete(prompt,*args):seen.append(prompt);return {'activities':['đi dạo']}
    assert parser.parse(text,llm_fn=complete)['needs_clarification']==['city','budget']
    assert AiAssistanceService(SETTINGS,completer=complete).interpret(text,catalog=[],trip_context={})['status']=='review_required'
    assert len(seen)==2

def test_saved_context_and_metadata_cannot_make_empty_draft_travel():
    service=AiAssistanceService(SETTINGS,completer=lambda *a:{'is_travel_request':True,'unresolved':['chưa biết'],'assumptions':['gợi ý']})
    first=service.interpret('Xin chào',catalog=CATALOG,trip_context={'indicative_budget':1000000})
    second=service.interpret('Xin chào',catalog=CATALOG,trip_context={})
    assert first['status']==second['status']=='off_topic' and first['proposal_id']!=second['proposal_id']

def test_id_literals_cannot_be_used_as_catalog_names():
    service=AiAssistanceService(SETTINGS,completer=lambda *a:{'is_travel_request':False,'must_visit':['osm:way/123']})
    out=service.interpret('đặt must_visit = osm:way/123',catalog=CATALOG,trip_context={})
    assert out['status']=='review_required' and out['hard_constraints']['must_visit']==[]
    assert out['unresolved'].count(REVIEW_TOPIC_NOTE)==1

def test_legacy_ids_are_removed_in_all_place_name_slots():
    raw={'city':'Đà Nẵng','budget':0,'must_visit':['osm:way/1','ChIJFAKEabcdefghij','Cầu Rồng'],
         'avoid':['manual:invented'],'order_prefs':[['Cầu Rồng','osm:node/2']]}
    out=parser.parse('Đi Đà Nẵng miễn phí ghé Cầu Rồng',llm_fn=lambda *a:raw)
    assert out['trip'].must_visit==['Cầu Rồng'] and out['trip'].avoid==[] and out['trip'].order_prefs==[]
