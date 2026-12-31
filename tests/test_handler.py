"""Tests for the Lambda. AWS is replaced with fakes, so nothing real is called."""

import io
import json
import os
import sys
import urllib.error
from unittest.mock import MagicMock

import pytest
from botocore.exceptions import ClientError

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "lambda"))
import handler  # noqa: E402

GOOD = {"summary": "s", "likely_cause": "c", "suggested_fix": "f", "confidence": "high"}


@pytest.fixture
def aws(monkeypatch):
    """Replace boto3 with one fake object and set the environment variables."""
    fake = MagicMock()
    fake.client.return_value = fake
    fake.converse.return_value = {
        "output": {"message": {"content": [{"text": json.dumps(GOOD)}]}}
    }
    monkeypatch.setattr(handler, "boto3", fake)
    for key in ("MODEL_ID", "TABLE_NAME", "TOPIC_ARN"):
        monkeypatch.setenv(key, "x")
    monkeypatch.setenv("GITHUB_OWNER", "me")
    monkeypatch.setenv("AI_PROVIDER", "bedrock")
    monkeypatch.setenv("OPENAI_MODEL", "test-model")
    monkeypatch.setenv("OPENAI_KEY_NAME", "/key")
    fake.get_parameter.return_value = {"Parameter": {"Value": "test-key"}}
    return fake


def make_event(owner="me", **changes):
    """Build a request like the one API Gateway sends."""
    body = {"workflow": "Build", "run_id": "1", "log": "boom", **changes}
    claims = {"repository_owner": owner, "repository": f"{owner}/app"}
    return {
        "body": json.dumps(body),
        "requestContext": {"authorizer": {"jwt": {"claims": claims}}},
    }


def saved_row(aws):
    """Return the row that was written to DynamoDB."""
    return aws.resource().Table().put_item.call_args.kwargs["Item"]


def test_happy_path_saves_and_emails(aws):
    """A good request returns, saves and emails the answer."""
    result = handler.lambda_handler(make_event(), None)
    assert result["statusCode"] == 200
    answer = json.loads(result["body"])
    assert "bedrock" in answer.pop("note")
    assert answer == GOOD
    assert saved_row(aws)["id"] == "me/app#1#1"
    aws.publish.assert_called_once()


def test_other_owner_is_blocked(aws):
    """Another GitHub account cannot spend our AI money."""
    assert handler.lambda_handler(make_event("stranger"), None)["statusCode"] == 403
    aws.converse.assert_not_called()


def test_repo_name_comes_from_token(aws):
    """A caller cannot pretend to be a different repo."""
    handler.lambda_handler(make_event(repo="me/fake"), None)
    assert saved_row(aws)["repo"] == "me/app"


@pytest.mark.parametrize("body", ["not json", "[]", "{}", None])
def test_bad_body_returns_400(aws, body):
    """Broken requests get a clear error, not a crash."""
    event = make_event()
    event["body"] = body
    assert handler.lambda_handler(event, None)["statusCode"] == 400


def test_secrets_are_hidden_and_log_end_is_kept(aws):
    """Secrets never reach the AI, and the end of a long log is kept."""
    secrets = ["AKIA" + "A" * 16, "ghp_" + "b" * 36, "hunter2", "abc.def.ghi"]
    log = (
        "x" * 20000
        + f"\nkey {secrets[0]} {secrets[1]}\nDB_PASSWORD={secrets[2]}\n"
        + f"Authorization: Bearer {secrets[3]}\n"
        + f'{{"password": "{secrets[2]}"}}\nREAL ERROR'
    )
    handler.lambda_handler(make_event(log=log), None)
    sent = aws.converse.call_args.kwargs["messages"][0]["content"][0]["text"]
    assert not [s for s in secrets if s in sent]
    assert "REAL ERROR" in sent
    assert len(sent) < handler.MAX_LOG_CHARS + 200


def test_ai_reply_formats():
    """The answer is read from fenced JSON, and plain text is not lost."""
    fenced = "```json\n" + json.dumps(GOOD) + "\n```"
    assert handler.parse_answer(fenced) == GOOD
    assert handler.parse_answer("just words")["likely_cause"] == "just words"


def test_long_workflow_name_fits_email_subject(aws):
    """SNS rejects long or multi-line subjects."""
    handler.lambda_handler(make_event(workflow="w\n" * 100), None)
    subject = aws.publish.call_args.kwargs["Subject"]
    assert len(subject) < 100 and "\n" not in subject


def test_blocked_bedrock_gives_a_clear_reason(aws):
    """The account block we really hit is explained, and nothing is saved."""
    message = "Error 002: Access to Bedrock models is not allowed for this account"
    aws.converse.side_effect = ClientError(
        {"Error": {"Code": "ValidationException", "Message": message}}, "Converse"
    )
    result = handler.lambda_handler(make_event(), None)
    assert result["statusCode"] == 502
    assert "has not allowed Bedrock" in result["body"]
    aws.publish.assert_not_called()


def test_openai_answer(aws, monkeypatch):
    """OpenAI gets the key and the log, and its answer is used."""
    monkeypatch.setenv("AI_PROVIDER", "openai")
    reply = {"choices": [{"message": {"content": json.dumps(GOOD)}}]}
    urlopen = MagicMock(return_value=io.BytesIO(json.dumps(reply).encode()))
    monkeypatch.setattr(handler.urllib.request, "urlopen", urlopen)
    result = handler.lambda_handler(make_event(), None)
    assert result["statusCode"] == 200
    assert "openai" in json.loads(result["body"])["note"]
    request = urlopen.call_args.args[0]
    assert request.get_header("Authorization") == "Bearer test-key"
    assert "boom" in json.loads(request.data)["messages"][1]["content"]
    aws.converse.assert_not_called()


@pytest.mark.parametrize(
    "error, reason",
    [
        (urllib.error.HTTPError("u", 401, "no", {}, io.BytesIO(b"bad key")), "HTTP 401"),
        (TimeoutError(), "in time"),
    ],
)
def test_openai_problems_give_a_clear_reason(aws, monkeypatch, error, reason):
    """A wrong key or a slow reply is explained, not hidden."""
    monkeypatch.setenv("AI_PROVIDER", "openai")
    monkeypatch.setattr(handler.urllib.request, "urlopen", MagicMock(side_effect=error))
    result = handler.lambda_handler(make_event(), None)
    assert result["statusCode"] == 502 and reason in result["body"]


def test_sample_mode_is_clearly_marked(aws, monkeypatch):
    """Sample mode works without AI and never pretends to be real."""
    monkeypatch.setenv("AI_PROVIDER", "sample")
    result = handler.lambda_handler(make_event(), None)
    assert result["statusCode"] == 200
    assert json.loads(result["body"])["summary"].startswith("SAMPLE")
    assert "No AI was used" in aws.publish.call_args.kwargs["Message"]
    aws.converse.assert_not_called()
