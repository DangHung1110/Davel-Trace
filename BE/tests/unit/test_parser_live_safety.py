"""Import only: the optional live evaluator is never executed or networked."""
from types import SimpleNamespace
import pytest
from BE.scripts.eval_parser_live import validate_local_settings, NoRedirect
from BE.app.services.llm import LLMError

@pytest.mark.parametrize('provider',['disabled','gemini','groq'])
def test_paid_or_disabled_provider_refused(provider):
    with pytest.raises(ValueError):validate_local_settings(SimpleNamespace(llm_provider=provider))

@pytest.mark.parametrize('provider',['local','compatible'])
@pytest.mark.parametrize('url',['http://localhost:1234/v1','http://127.0.0.1:11434','http://[::1]:1234/v1'])
def test_loopback_only_allowed(provider,url):
    validate_local_settings(SimpleNamespace(llm_provider=provider,ollama_url=url,llm_api_url=url))

@pytest.mark.parametrize('url',['https://api.example.com/v1','http://localhost.evil.test','http://user:password@localhost/v1','file:///localhost','http://localhost/v1?token=secret'])
def test_remote_or_credential_url_refused(url):
    with pytest.raises(ValueError):validate_local_settings(SimpleNamespace(llm_provider='compatible',llm_api_url=url))

def test_redirects_never_follow_provider_elsewhere():
    with pytest.raises(LLMError,match='redirects are disabled'):NoRedirect().redirect_request(None,None,302,'',{},'https://elsewhere.test')
