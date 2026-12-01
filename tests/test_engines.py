import json
import logging
from dataclasses import replace

import httpx
import pytest
from conftest import FAKE_AUDIO, RESOURCE_ID, RecordingTransport, fake_token

from foundry_tts import engines
from foundry_tts.errors import TtsError


def test_speech_posts_ssml_with_entra_token_and_output_format(settings, client, transport):
    audio = engines.synthesize_speech("<speak/>", settings, client, fake_token)

    assert audio == FAKE_AUDIO
    (request,) = transport.requests
    assert str(request.url) == "https://eastus2.tts.speech.microsoft.com/cognitiveservices/v1"
    assert request.headers["Authorization"] == f"Bearer aad#{RESOURCE_ID}#entra-token"
    assert request.headers["Content-Type"].startswith("application/ssml+xml")
    assert request.headers["X-Microsoft-OutputFormat"] == settings.speech.output_format
    assert request.headers["User-Agent"] == "foundry-tts"
    assert request.content == b"<speak/>"


def test_openai_posts_json_with_deployment_voice_and_instructions(settings, client, transport):
    audio = engines.synthesize_openai(
        "Hello",
        voice="marin",
        instructions="Calm.",
        settings=settings,
        client=client,
        get_token=fake_token,
    )

    assert audio == FAKE_AUDIO
    (request,) = transport.requests
    assert str(request.url) == "https://fdy-test.openai.azure.com/openai/v1/audio/speech"
    assert request.headers["Authorization"] == "Bearer entra-token"
    assert json.loads(request.content) == {
        "model": "gpt-4o-mini-tts",
        "input": "Hello",
        "voice": "marin",
        "response_format": "mp3",
        "instructions": "Calm.",
    }


def test_openai_sends_no_instructions_when_empty(settings, client, transport):
    engines.synthesize_openai(
        "Hi",
        voice="cedar",
        instructions="",
        settings=settings,
        client=client,
        get_token=fake_token,
    )
    assert "instructions" not in json.loads(transport.requests[0].content)


def test_openai_refuses_text_over_the_limit_before_calling_azure(settings, client, transport):
    too_long = "a" * (settings.openai.max_input_chars + 1)
    with pytest.raises(TtsError, match="at most 4096"):
        engines.synthesize_openai(
            too_long, voice="v", instructions="", settings=settings, client=client,
            get_token=fake_token,
        )  # fmt: skip
    assert transport.requests == []


@pytest.mark.parametrize(
    ("status", "content", "message"),
    [
        (401, b"Unauthorized: token invalid", "HTTP 401.*token invalid"),
        (400, b"", "HTTP 400.*Bad Request"),
        (200, b"", "empty audio"),
    ],
)
def test_speech_errors_stop_with_status_and_detail(settings, status, content, message):
    with (
        httpx.Client(transport=RecordingTransport(status, content)) as client,
        pytest.raises(TtsError, match=message),
    ):
        engines.synthesize_speech("<speak/>", settings, client, fake_token)


def test_network_failure_is_reported(settings):
    def fail(request):
        raise httpx.ConnectError("no route", request=request)

    with (
        httpx.Client(transport=httpx.MockTransport(fail)) as client,
        pytest.raises(TtsError, match="Could not reach Azure Speech"),
    ):
        engines.synthesize_speech("<speak/>", settings, client, fake_token)


@pytest.mark.parametrize(
    ("output_format", "extension"),
    [("audio-24khz-160kbitrate-mono-mp3", ".mp3"), ("riff-24khz-16bit-mono-pcm", ".wav")],
)
def test_speech_extension(output_format, extension):
    assert engines.speech_extension(output_format) == extension


def test_unsupported_formats_are_refused():
    with pytest.raises(TtsError, match="not supported"):
        engines.speech_extension("ogg-24khz-16bit-mono-opus")
    with pytest.raises(TtsError, match="not supported"):
        engines.openai_extension("pcm")
    assert engines.openai_extension("wav") == ".wav"


# ---- retries: a stalled, dropped or throttled request is sent again ----


class ScriptedTransport(httpx.MockTransport):
    """Answers each request with the next step: an HTTP status, or an exception to raise."""

    def __init__(self, *steps):
        self.requests: list[httpx.Request] = []
        remaining = list(steps)

        def handler(request: httpx.Request) -> httpx.Response:
            self.requests.append(request)
            step = remaining.pop(0)
            if isinstance(step, type) and issubclass(step, Exception):
                raise step("The read operation timed out", request=request)
            return httpx.Response(step, content=FAKE_AUDIO if step == 200 else b"busy")

        super().__init__(handler)


def scripted(*steps):
    transport = ScriptedTransport(*steps)
    return transport, httpx.Client(transport=transport)


def test_a_timed_out_request_is_sent_again(settings, waits, caplog):
    transport, client = scripted(httpx.ReadTimeout, 200)
    with client, caplog.at_level(logging.WARNING):
        audio = engines.synthesize_speech("<speak/>", settings, client, fake_token)

    assert audio == FAKE_AUDIO
    assert len(transport.requests) == 2
    assert transport.requests[1].content == b"<speak/>"
    assert waits == [5.0]
    (record,) = caplog.records
    assert record.levelname == "WARNING"
    assert (record.service, record.reason, record.attempt, record.tries) == (
        "Azure Speech",
        "ReadTimeout: The read operation timed out",
        1,
        3,
    )


def test_each_retry_waits_twice_as_long(settings, waits):
    transport, client = scripted(503, httpx.ConnectError, 200)
    with client:
        assert engines.synthesize_speech("<speak/>", settings, client, fake_token) == FAKE_AUDIO
    assert len(transport.requests) == 3
    assert waits == [5.0, 10.0]


def test_a_request_that_keeps_timing_out_fails_after_the_last_try(settings, waits):
    transport, client = scripted(httpx.ReadTimeout, httpx.ReadTimeout, httpx.ReadTimeout)
    with (
        client,
        pytest.raises(TtsError, match=r"Could not reach Azure Speech .*\(3 tries\).*timed out"),
    ):
        engines.synthesize_speech("<speak/>", settings, client, fake_token)
    assert len(transport.requests) == 3
    assert waits == [5.0, 10.0]


def test_a_request_still_throttled_after_the_last_try_reports_the_status(settings):
    transport, client = scripted(429, 429, 429)
    with client, pytest.raises(TtsError, match="HTTP 429.*busy"):
        engines.synthesize_speech("<speak/>", settings, client, fake_token)
    assert len(transport.requests) == 3


@pytest.mark.parametrize("status", [400, 401, 403, 404])
def test_a_request_azure_refuses_is_not_sent_again(settings, waits, status):
    transport, client = scripted(status)
    with client, pytest.raises(TtsError, match=f"HTTP {status}"):
        engines.synthesize_speech("<speak/>", settings, client, fake_token)
    assert len(transport.requests) == 1
    assert waits == []


def test_no_retry_when_retries_is_zero(settings, waits):
    no_retry = replace(settings, http=replace(settings.http, retries=0))
    transport, client = scripted(httpx.ReadTimeout)
    with client, pytest.raises(TtsError, match=r"\(1 try\)"):
        engines.synthesize_speech("<speak/>", no_retry, client, fake_token)
    assert len(transport.requests) == 1
    assert waits == []


def test_the_openai_engine_and_the_voice_list_retry_too(settings, waits):
    transport, client = scripted(502, 200)
    with client:
        engines.synthesize_openai(
            "Hi", voice="marin", instructions="", settings=settings, client=client,
            get_token=fake_token,
        )  # fmt: skip
    assert len(transport.requests) == 2

    voices = httpx.Response(200, json=[{"ShortName": "en-US-AvaNeural"}])
    answers = [httpx.Response(504), voices]
    with httpx.Client(transport=httpx.MockTransport(lambda request: answers.pop(0))) as client:
        assert engines.list_speech_voices(settings, client, fake_token) == [
            {"ShortName": "en-US-AvaNeural"}
        ]
    assert waits == [5.0, 5.0]
