"""Optional MANUAL parser evaluation. Not run by the implementation task.

Uses only configured loopback local/compatible endpoints. Outputs synthetic
fixture results under E:/davel_parser_eval; never logs credentials or settings.
"""
from __future__ import annotations
import ipaddress
import json
import sys
import time
import urllib.request
from pathlib import Path
from urllib.parse import urlsplit

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from BE.app.core.config import get_settings
from BE.app.modules.ai_assistance.service import AiAssistanceService
from BE.app.modules.catalog.infrastructure import load_catalog
from BE.app.services.llm import complete_json, LLMError
from BE.app.services.parser import parse

def require_loopback(url: str) -> None:
    parsed=urlsplit(url)
    host=parsed.hostname or ''
    try:local=ipaddress.ip_address(host).is_loopback
    except ValueError:local=host.lower()=='localhost'
    if not local or parsed.scheme not in ('http','https') or parsed.username is not None or parsed.password is not None or parsed.query or parsed.fragment:
        raise ValueError('Only a loopback endpoint without URL credentials is allowed')

def validate_local_settings(settings) -> None:
    if settings.llm_provider not in ('local','compatible'):
        raise ValueError('Live evaluator allows only local or loopback compatible providers')
    require_loopback(settings.ollama_url if settings.llm_provider=='local' else settings.llm_api_url)

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs):
        raise LLMError('config','Local endpoint redirects are disabled')

def make_transport(settings):
    opener=urllib.request.build_opener(NoRedirect())
    def send(url,headers,body):
        require_loopback(url)
        request=urllib.request.Request(url,data=json.dumps(body).encode('utf-8'),headers=headers,method='POST')
        with opener.open(request,timeout=settings.llm_timeout_seconds) as response:data=json.load(response)
        if 'message' in data:return {'text':(data.get('message') or {}).get('content','')}
        choices=data.get('choices') or []
        return {'text':(choices[0].get('message') or {}).get('content','') if choices else ''}
    return send

def main() -> int:
    settings=get_settings()
    try:validate_local_settings(settings)
    except ValueError:
        print('Refused: configure a local/compatible loopback provider. No request sent.')
        return 2
    fixture=Path(__file__).resolve().parents[1]/'tests/fixtures/parser_guardrails.jsonl'
    cases=[json.loads(s) for s in fixture.read_text(encoding='utf-8').splitlines() if s.strip()]
    assert len(cases)==40
    output=Path('E:/davel_parser_eval')/('run_'+str(time.time_ns()));output.mkdir(parents=True,exist_ok=False)
    transport=make_transport(settings)
    def complete(prompt,schema,*unused):return complete_json(prompt,schema,transport=transport,settings=settings)
    service=AiAssistanceService(settings,completer=complete)
    catalog=load_catalog()['pois'];counts={p:dict(correct=0,scored=0,errors=0) for p in ('interpret','parse')}
    with (output/'results.jsonl').open('x',encoding='utf-8') as f:
        for case in cases:
            row={'id':case['id'],'expected_off_topic':case['expected']['off_topic'],'paths':{}}
            for path in counts:
                try:
                    result=(service.interpret(case['text'],catalog=catalog,trip_context={}) if path=='interpret' else parse(case['text'],llm_fn=complete))
                    detected=result.get('status')=='off_topic' if path=='interpret' else bool(result.get('off_topic'))
                    counts[path]['scored']+=1;counts[path]['correct']+=detected==row['expected_off_topic']
                    row['paths'][path]={'off_topic':detected,'result':result}
                except LLMError as exc:
                    counts[path]['errors']+=1;row['paths'][path]={'error':exc.reason}
                except ValueError:
                    counts[path]['errors']+=1;row['paths'][path]={'error':'validation'}
            f.write(json.dumps(row,ensure_ascii=False,default=lambda obj:obj.model_dump(mode='json'))+'\n');f.flush()
    for path,c in counts.items():
        c['accuracy']=c['correct']/c['scored'] if c['scored'] else None
        print(f"{path}: {c['correct']}/{c['scored']} correct, errors={c['errors']}")
    with (output/'summary.json').open('x',encoding='utf-8') as f:json.dump(counts,f,indent=2)
    return 0

if __name__=='__main__':raise SystemExit(main())
