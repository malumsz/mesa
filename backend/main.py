import os
import json
import mimetypes
import tempfile
import time
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path
from typing import Literal
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlparse, parse_qs
from urllib.request import Request, urlopen
from fastapi import Depends, FastAPI, Header, HTTPException, status
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field
from youtube_transcript_api import YouTubeTranscriptApi
from google import genai
from google.genai import errors as genai_errors
from google.genai import types

app = FastAPI(
    title="Recipe Import API",
    version="1.3.0"
)

MAX_TIKTOK_DURATION_SECONDS = 3 * 60
MAX_TIKTOK_FILE_BYTES = 100 * 1024 * 1024
GEMINI_FILE_PROCESSING_TIMEOUT_SECONDS = 45
APIFY_TIKTOK_ACTOR = "happy_b~tiktok-video-scraper"
APIFY_RESPONSE_MAX_BYTES = 1024 * 1024
TIKTOK_MEDIA_HOST_SUFFIXES = (
    ".tiktokcdn.com", ".tiktokcdn-us.com", ".tiktokv.com", ".byteoversea.com",
)

def get_gemini_client() -> genai.Client:
    """Cria o cliente somente quando a variável segura estiver configurada."""
    api_key = os.getenv("GEMINI_API_KEY")
    if not api_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="O serviço de IA ainda não foi configurado.",
        )
    return genai.Client(api_key=api_key)


def require_api_key(x_api_key: str | None = Header(default=None)) -> None:
    """Restringe o uso da API ao aplicativo configurado com a mesma chave."""
    expected_key = os.getenv("MESA_API_KEY")
    if not expected_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="A autenticação do serviço ainda não foi configurada.",
        )
    if x_api_key != expected_key:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Chave de acesso inválida.",
        )


# --- DTOs do Transcript ---

class TranscriptRequest(BaseModel):
    url: str


class TranscriptSegment(BaseModel):
    text: str
    start: float
    duration: float


class TranscriptResponse(BaseModel):
    video_id: str
    transcript: str
    segments: list[TranscriptSegment]


# --- DTOs da Receita (Mapeados exatamente para o SwiftUI) ---

class IngredientDTO(BaseModel):
    amount: str = Field(description="Quantidade e unidade exata. Ex: '1 colher de sopa', '200g', 'a gosto'")
    name: str = Field(description="Nome limpo do ingrediente. Ex: 'manteiga', 'carne moída'")


class InstructionStepDTO(BaseModel):
    number: int = Field(description="Número sequencial do passo iniciando em 1")
    text: str = Field(description="Descrição clara e objetiva do passo do modo de preparo")


class RecipeDTO(BaseModel):
    title: str = Field(description="Título apetitoso e descritivo da receita")
    summary: str = Field(description="Resumo/descrição breve da receita em 1 ou 2 frases")
    tags: list[str] = Field(description="Tags relevantes (ex: ['Almoço', 'Rápido', 'Carne'])")
    prep_time_minutes: int = Field(description="Tempo estimado de preparo em minutos como NÚMERO INTEIRO (ex: 30)")
    servings: int = Field(description="Rendimento em NÚMERO INTEIRO de porções (ex: 4)")
    ingredients: list[IngredientDTO] = Field(default_factory=list, description="Lista de ingredientes")
    instructions: list[InstructionStepDTO] = Field(default_factory=list, description="Passos do modo de preparo")


class ParseRecipeRequest(BaseModel):
    transcript: str


class ImportRecipeRequest(BaseModel):
    url: str
    language: Literal["pt-BR", "en"] = "pt-BR"


class RecipeResponse(BaseModel):
    recipes: list[RecipeDTO]


# --- Funções Auxiliares ---

RECIPE_EXTRACTION_PROMPT = """
Você é um chef de cozinha especialista em extração e estruturação de receitas.
Analise o conteúdo fornecido e extraia todas as receitas apresentadas.

Instruções:
1. Ignore propagandas, saudações, vinhetas e assuntos alheios à culinária.
2. Separe 'amount' (quantidade/unidade) e 'name' (nome do ingrediente).
3. Ordene as instruções numerando cada passo ('number' e 'text').
4. 'prep_time_minutes' e 'servings' devem ser números inteiros.
5. Quando tempo ou rendimento não forem informados, estime valores razoáveis.
"""


def recipe_extraction_prompt(language: str) -> str:
    if language == "en":
        language_instruction = "Write every recipe field in English."
    else:
        language_instruction = "Escreva todos os campos da receita em português do Brasil."

    return f"{RECIPE_EXTRACTION_PROMPT}\n6. {language_instruction}"


def recipe_response_from_gemini(response) -> RecipeResponse:
    if hasattr(response, "parsed") and response.parsed is not None:
        if isinstance(response.parsed, RecipeResponse):
            return response.parsed
        if isinstance(response.parsed, dict):
            return RecipeResponse(**response.parsed)

    raw_text = response.text.strip()
    if raw_text.startswith("```json"):
        raw_text = raw_text.replace("```json", "", 1)
    if raw_text.startswith("```"):
        raw_text = raw_text.replace("```", "", 1)
    if raw_text.endswith("```"):
        raw_text = raw_text[:-3]

    return RecipeResponse(**json.loads(raw_text.strip()))

def extract_video_id(url: str) -> str | None:
    """
    Extrai o ID de um vídeo do YouTube a partir da URL fornecida.
    """
    try:
        parsed = urlparse(url.strip())
    except Exception:
        return None

    host = parsed.netloc.lower().replace("www.", "")

    if host in {"youtube.com", "m.youtube.com"}:
        query = parse_qs(parsed.query)
        video_id = query.get("v", [None])[0]
        if video_id:
            return video_id

        path_parts = [p for p in parsed.path.split("/") if p]
        if len(path_parts) >= 2 and path_parts[0] in {"shorts", "embed", "live"}:
            return path_parts[1]

    if host == "youtu.be":
        video_id = parsed.path.strip("/").split("/")[0]
        if video_id:
            return video_id

    return None


def is_tiktok_url(url: str) -> bool:
    """Aceita somente links HTTPS pertencentes ao TikTok."""
    try:
        parsed = urlparse(url.strip())
    except Exception:
        return False

    host = (parsed.hostname or "").lower()
    valid_hosts = {
        "tiktok.com", "www.tiktok.com", "m.tiktok.com",
        "vm.tiktok.com", "vt.tiktok.com",
    }
    return parsed.scheme == "https" and host in valid_hosts and bool(parsed.path.strip("/"))


class TikTokVideoTooLongError(Exception):
    pass


class TikTokVideoTooLargeError(Exception):
    pass


class TikTokProviderQuotaError(Exception):
    pass


class TikTokProviderUnavailableError(Exception):
    pass


@dataclass(frozen=True)
class TikTokSource:
    media_url: str
    title: str
    description: str
    duration_seconds: float | None


@dataclass(frozen=True)
class TikTokMedia:
    path: Path
    title: str
    description: str


def fetch_tiktok_metadata(url: str) -> tuple[str, str]:
    """Obtém título/descrição pelo oEmbed público oficial do TikTok."""
    endpoint = "https://www.tiktok.com/oembed?" + urlencode({"url": url})
    request = Request(endpoint, headers={"User-Agent": "Mesa/1.0"})
    try:
        with urlopen(request, timeout=10) as response:
            if response.length and response.length > 256 * 1024:
                return "", ""
            payload = json.loads(response.read(256 * 1024))
    except (HTTPError, URLError, TimeoutError, json.JSONDecodeError):
        return "", ""

    return str(payload.get("title") or ""), str(payload.get("title") or "")


def _is_trusted_tiktok_media_url(url: str) -> bool:
    parsed = urlparse(url)
    host = (parsed.hostname or "").lower()
    return parsed.scheme == "https" and any(
        host == suffix[1:] or host.endswith(suffix)
        for suffix in TIKTOK_MEDIA_HOST_SUFFIXES
    )


def fetch_apify_tiktok_source(url: str) -> TikTokSource:
    """Executa o ator da Apify e devolve os dados necessários para o download."""
    token = os.getenv("APIFY_API_TOKEN")
    if not token:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="O importador do TikTok ainda não foi configurado.",
        )

    endpoint = (
        f"https://api.apify.com/v2/acts/{APIFY_TIKTOK_ACTOR}/"
        "run-sync-get-dataset-items?timeout=35&memory=256"
    )
    request = Request(
        endpoint,
        data=json.dumps({"videoUrls": [url]}).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "User-Agent": "Mesa/1.0",
        },
        method="POST",
    )

    try:
        with urlopen(request, timeout=40) as response:
            raw_payload = response.read(APIFY_RESPONSE_MAX_BYTES + 1)
    except HTTPError as error:
        if error.code in {402, 429}:
            raise TikTokProviderQuotaError from error
        raise TikTokProviderUnavailableError from error
    except (URLError, TimeoutError) as error:
        raise TikTokProviderUnavailableError from error

    if len(raw_payload) > APIFY_RESPONSE_MAX_BYTES:
        raise TikTokProviderUnavailableError

    try:
        payload = json.loads(raw_payload)
        item = payload[0]
    except (json.JSONDecodeError, IndexError, KeyError, TypeError) as error:
        raise TikTokProviderUnavailableError from error

    duration_ms = item.get("videoDurationMs")
    duration_seconds = float(duration_ms) / 1000 if duration_ms is not None else None
    if duration_seconds and duration_seconds > MAX_TIKTOK_DURATION_SECONDS:
        raise TikTokVideoTooLongError

    media_url = next(
        (str(item.get(field)) for field in (
            "videoDownloadNoWatermarkUrl", "videoDownloadUrl", "videoPlayUrl",
        ) if item.get(field)),
        "",
    )
    if not _is_trusted_tiktok_media_url(media_url):
        raise TikTokProviderUnavailableError

    description = str(item.get("description") or "")
    return TikTokSource(
        media_url=media_url,
        title=str(item.get("title") or description),
        description=description,
        duration_seconds=duration_seconds,
    )


@contextmanager
def downloaded_tiktok_video(url: str):
    """Baixa um único vídeo público e remove o arquivo ao finalizar."""
    with tempfile.TemporaryDirectory(prefix="mesa-tiktok-") as directory:
        source = fetch_apify_tiktok_source(url)
        oembed_title, oembed_description = fetch_tiktok_metadata(url)
        video_path = Path(directory) / "video.mp4"
        request = Request(source.media_url, headers={"User-Agent": "Mesa/1.0"})
        try:
            with urlopen(request, timeout=25) as response:
                content_length = response.headers.get("Content-Length")
                if content_length and int(content_length) > MAX_TIKTOK_FILE_BYTES:
                    raise TikTokVideoTooLargeError

                downloaded_bytes = 0
                with video_path.open("wb") as video_file:
                    while chunk := response.read(1024 * 1024):
                        downloaded_bytes += len(chunk)
                        if downloaded_bytes > MAX_TIKTOK_FILE_BYTES:
                            raise TikTokVideoTooLargeError
                        video_file.write(chunk)
        except TikTokVideoTooLargeError:
            raise
        except (HTTPError, URLError, TimeoutError, OSError, ValueError) as error:
            raise TikTokProviderUnavailableError from error

        if not video_path.exists() or video_path.stat().st_size == 0:
            raise TikTokProviderUnavailableError

        title = source.title or oembed_title
        description = source.description or oembed_description
        yield TikTokMedia(path=video_path, title=title, description=description)


def analyze_tiktok_recipe(
    url: str,
    language: str,
    gemini_client: genai.Client,
) -> RecipeResponse:
    """Extrai, analisa e apaga o arquivo remoto do Gemini ao terminar."""
    uploaded_file = None
    try:
        with downloaded_tiktok_video(url) as media:
            mime_type = mimetypes.guess_type(media.path.name)[0] or "video/mp4"
            uploaded_file = gemini_client.files.upload(
                file=media.path,
                config={"mime_type": mime_type},
            )

            deadline = time.monotonic() + GEMINI_FILE_PROCESSING_TIMEOUT_SECONDS
            while uploaded_file.state == types.FileState.PROCESSING:
                if time.monotonic() >= deadline:
                    raise TimeoutError("O Gemini demorou demais para processar o vídeo.")
                time.sleep(1)
                uploaded_file = gemini_client.files.get(name=uploaded_file.name)

            if uploaded_file.state == types.FileState.FAILED:
                raise ValueError("O Gemini não conseguiu processar o vídeo.")

            response = gemini_client.models.generate_content(
                model=os.getenv("GEMINI_MODEL", "gemini-3.6-flash"),
                contents=types.Content(
                    parts=[
                        types.Part.from_uri(
                            file_uri=uploaded_file.uri,
                            mime_type=uploaded_file.mime_type or mime_type,
                            media_resolution=types.PartMediaResolutionLevel.MEDIA_RESOLUTION_HIGH,
                        ),
                        types.Part(
                            text=(
                                recipe_extraction_prompt(language)
                                + "\n\nUse the TikTok title and description as an additional source. "
                                "They may contain exact ingredients or measurements that are not spoken aloud. "
                                "Reconcile them with the video and do not invent missing information."
                                f"\nTikTok title: {media.title or '(not provided)'}"
                                f"\nTikTok description: {media.description or '(not provided)'}"
                            )
                        ),
                    ]
                ),
                config=types.GenerateContentConfig(
                    response_mime_type="application/json",
                    response_schema=RecipeResponse,
                    temperature=0.1,
                ),
            )
            return recipe_response_from_gemini(response)
    finally:
        if uploaded_file is not None and uploaded_file.name:
            try:
                gemini_client.files.delete(name=uploaded_file.name)
            except Exception as error:
                print("[TikTok File Cleanup Error]:", str(error))


# --- Endpoints ---

@app.get("/api/health")
def health_check():
    return {"status": "ok", "version": app.version}


@app.get("/auth/confirmed", response_class=HTMLResponse)
def email_confirmation_page():
    """Página intermediária para callbacks de e-mail em navegadores móveis."""
    return """<!doctype html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <meta name="color-scheme" content="light dark">
  <title>E-mail confirmado | Mesa</title>
  <style>
    :root { color-scheme: light; --bg:#f6f2ea; --card:#fff; --text:#28231f; --muted:#716860; --accent:#d96f4b; }
    @media (prefers-color-scheme:dark) { :root { color-scheme:dark; --bg:#191714; --card:#25221e; --text:#f8f3eb; --muted:#bdb3aa; } }
    * { box-sizing:border-box; }
    body { margin:0; min-height:100vh; display:grid; place-items:center; padding:24px; background:var(--bg); color:var(--text); font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif; }
    main { width:min(100%,480px); padding:42px 30px; text-align:center; background:var(--card); border-radius:26px; box-shadow:0 14px 45px rgba(52,43,35,.12); }
    .brand { display:inline-block; padding:12px 17px; border-radius:17px; background:var(--accent); color:white; font-size:25px; font-weight:800; }
    .icon { margin:28px auto 18px; width:64px; height:64px; display:grid; place-items:center; border-radius:50%; background:#e3f5e8; color:#247a3d; font-size:34px; font-weight:700; }
    h1 { margin:0 0 12px; font-size:28px; }
    p { margin:0 auto 28px; color:var(--muted); line-height:1.55; }
    a { display:inline-block; padding:15px 24px; border-radius:14px; background:var(--accent); color:white; font-weight:700; text-decoration:none; }
    small { display:block; margin-top:20px; color:var(--muted); line-height:1.45; }
  </style>
</head>
<body>
  <main>
    <div class="brand">mesa</div>
    <div class="icon" id="icon">✓</div>
    <h1 id="title">E-mail confirmado!</h1>
    <p id="message">Sua conta está pronta. Agora você pode voltar ao Mesa.</p>
    <a id="open-app" href="mesa://auth-callback">Abrir o Mesa</a>
    <small id="hint">Se o aplicativo não abrir automaticamente, toque no botão acima.</small>
  </main>
  <script>
    const params = new URLSearchParams(location.hash.slice(1));
    const query = new URLSearchParams(location.search);
    const hasError = params.has("error") || params.has("error_code") || query.has("error") || query.has("error_code");
    const isEnglish = (navigator.language || "").toLowerCase().startsWith("en");
    const callback = "mesa://auth-callback" + location.search + location.hash;
    const button = document.getElementById("open-app");
    button.href = callback;

    if (hasError) {
      document.getElementById("icon").textContent = "!";
      document.getElementById("title").textContent = isEnglish ? "Unable to confirm" : "Não foi possível confirmar";
      document.getElementById("message").textContent = isEnglish ? "This link is invalid or expired. Request a new confirmation email in Mesa." : "Este link é inválido ou expirou. Solicite um novo e-mail de confirmação no Mesa.";
    } else if (isEnglish) {
      document.documentElement.lang = "en";
      document.getElementById("title").textContent = "Email confirmed!";
      document.getElementById("message").textContent = "Your account is ready. You can now return to Mesa.";
      button.textContent = "Open Mesa";
      document.getElementById("hint").textContent = "If the app does not open automatically, tap the button above.";
    }

    if (!hasError) setTimeout(() => { location.href = callback; }, 700);
  </script>
</body>
</html>"""


@app.post(
    "/api/transcript",
    response_model=TranscriptResponse,
    dependencies=[Depends(require_api_key)],
)
def get_transcript(request: TranscriptRequest):
    video_id = extract_video_id(request.url)

    if not video_id:
        raise HTTPException(
            status_code=400,
            detail="URL do YouTube inválida."
        )

    try:
        api = YouTubeTranscriptApi()
        transcript = api.fetch(
            video_id,
            languages=["pt-BR", "pt", "en", "es"]
        )

        raw_segments = transcript.to_raw_data()

        segments = [
            TranscriptSegment(
                text=segment["text"],
                start=segment["start"],
                duration=segment["duration"]
            )
            for segment in raw_segments
        ]

        full_text = " ".join(segment.text for segment in segments)

        return TranscriptResponse(
            video_id=video_id,
            transcript=full_text,
            segments=segments
        )

    except Exception as error:
        print(f"[Transcript Error] ID {video_id}:", error)
        raise HTTPException(
            status_code=500,
            detail=f"Não foi possível obter a transcrição do vídeo: {str(error)}"
        )


@app.post(
    "/api/parse-recipe",
    response_model=RecipeResponse,
    dependencies=[Depends(require_api_key)],
)
def parse_recipe(request: ParseRecipeRequest):
    clean_transcript = request.transcript.strip()
    if not clean_transcript:
        raise HTTPException(
            status_code=400,
            detail="A transcrição enviada está vazia."
        )

    prompt = f"{recipe_extraction_prompt('pt-BR')}\n\nTranscrição do vídeo:\n{clean_transcript[:25000]}"

    try:
        model_name = os.getenv("GEMINI_MODEL", "gemini-3.6-flash")
        gemini_client = get_gemini_client()
        response = gemini_client.models.generate_content(
            model=model_name,
            contents=prompt,
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
                response_schema=RecipeResponse,
                temperature=0.1,
            ),
        )

        return recipe_response_from_gemini(response)

    except HTTPException:
        raise
    except Exception as error:
        print("[Parse Recipe Error]:", str(error))
        raise HTTPException(
            status_code=500,
            detail=f"Falha ao estruturar a receita com a IA: {str(error)}"
        )


@app.post(
    "/api/import-recipe",
    response_model=RecipeResponse,
    dependencies=[Depends(require_api_key)],
)
def import_recipe(request: ImportRecipeRequest):
    """Analisa um vídeo público do YouTube ou TikTok."""
    clean_url = request.url.strip()
    is_youtube = extract_video_id(clean_url) is not None
    is_tiktok = is_tiktok_url(clean_url)
    if not is_youtube and not is_tiktok:
        raise HTTPException(status_code=400, detail="URL de vídeo inválida.")

    try:
        gemini_client = get_gemini_client()
        if is_tiktok:
            return analyze_tiktok_recipe(clean_url, request.language, gemini_client)

        model_name = os.getenv("GEMINI_MODEL", "gemini-3.6-flash")
        response = gemini_client.models.generate_content(
            model=model_name,
            contents=types.Content(
                parts=[
                    types.Part(
                        file_data=types.FileData(file_uri=clean_url)
                    ),
                    types.Part(text=recipe_extraction_prompt(request.language)),
                ]
            ),
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
                response_schema=RecipeResponse,
                temperature=0.1,
            ),
        )
        return recipe_response_from_gemini(response)
    except TikTokVideoTooLongError as error:
        raise HTTPException(
            status_code=422,
            detail="O vídeo do TikTok deve ter no máximo 3 minutos.",
        ) from error
    except TikTokVideoTooLargeError as error:
        raise HTTPException(
            status_code=413,
            detail="O vídeo do TikTok deve ter no máximo 100 MB.",
        ) from error
    except TikTokProviderQuotaError as error:
        raise HTTPException(
            status_code=429,
            detail=(
                "A cota gratuita de importações do TikTok foi atingida. "
                "Tente novamente após a renovação da cota."
            ),
        ) from error
    except TikTokProviderUnavailableError as error:
        print("[TikTok Extraction Error]:", str(error))
        raise HTTPException(
            status_code=502,
            detail=(
                "Não foi possível acessar este vídeo do TikTok. "
                "Confira se ele é público e tente novamente."
            ),
        ) from error
    except HTTPException:
        raise
    except genai_errors.ClientError as error:
        if error.code == 429:
            raise HTTPException(
                status_code=429,
                detail=(
                    "A cota gratuita de importações foi atingida. "
                    "Tente novamente mais tarde."
                ),
            ) from error
        print("[Video Import Client Error]:", str(error))
        raise HTTPException(
            status_code=502,
            detail=(
                "Não foi possível analisar este vídeo. Confira se ele é público "
                "e tente novamente em alguns instantes."
            ),
        ) from error
    except Exception as error:
        print("[Video Import Error]:", str(error))
        raise HTTPException(
            status_code=502,
            detail=(
                "Não foi possível analisar este vídeo. Confira se ele é público "
                "e tente novamente em alguns instantes."
            ),
        )
