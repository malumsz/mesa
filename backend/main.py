import os
import json
from typing import Literal
from urllib.parse import urlparse, parse_qs
from fastapi import Depends, FastAPI, Header, HTTPException, status
from pydantic import BaseModel, Field
from youtube_transcript_api import YouTubeTranscriptApi
from google import genai
from google.genai import errors as genai_errors
from google.genai import types

app = FastAPI(
    title="Recipe Import API",
    version="1.2.0"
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


# --- Endpoints ---

@app.get("/api/health")
def health_check():
    return {"status": "ok", "version": app.version}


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
    """Envia um vídeo público do YouTube diretamente para análise do Gemini."""
    if not extract_video_id(request.url):
        raise HTTPException(status_code=400, detail="URL do YouTube inválida.")

    try:
        model_name = os.getenv("GEMINI_MODEL", "gemini-3.6-flash")
        gemini_client = get_gemini_client()
        response = gemini_client.models.generate_content(
            model=model_name,
            contents=types.Content(
                parts=[
                    types.Part(
                        file_data=types.FileData(file_uri=request.url.strip())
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
