import os
import unittest
from unittest.mock import patch

from fastapi.testclient import TestClient
from google.genai import errors as genai_errors

from backend import main


class RecipeImportAPITests(unittest.TestCase):
    def setUp(self):
        self.api_key = "test-only-key"
        self.headers = {"X-API-Key": self.api_key}
        self.environment = patch.dict(
            os.environ,
            {"MESA_API_KEY": self.api_key},
            clear=False,
        )
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.client = TestClient(main.app)

    def test_health_check_is_public(self):
        response = self.client.get("/api/health")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "ok")

    def test_email_confirmation_page_is_public_and_opens_app(self):
        response = self.client.get("/auth/confirmed")

        self.assertEqual(response.status_code, 200)
        self.assertIn("text/html", response.headers["content-type"])
        self.assertIn("E-mail confirmado!", response.text)
        self.assertIn("mesa://auth-callback", response.text)

    def test_private_endpoint_rejects_missing_api_key(self):
        response = self.client.post(
            "/api/import-recipe",
            json={"url": "https://youtu.be/abcdefghijk"},
        )

        self.assertEqual(response.status_code, 401)

    def test_supported_youtube_url_formats(self):
        cases = {
            "https://www.youtube.com/watch?v=abcdefghijk": "abcdefghijk",
            "https://youtu.be/abcdefghijk": "abcdefghijk",
            "https://youtube.com/shorts/abcdefghijk": "abcdefghijk",
            "https://youtube.com/embed/abcdefghijk": "abcdefghijk",
            "https://youtube.com/live/abcdefghijk": "abcdefghijk",
        }

        for url, expected_id in cases.items():
            with self.subTest(url=url):
                self.assertEqual(main.extract_video_id(url), expected_id)

    def test_invalid_youtube_url_is_rejected(self):
        response = self.client.post(
            "/api/transcript",
            headers=self.headers,
            json={"url": "https://example.com/video"},
        )

        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.json()["detail"], "URL do YouTube inválida.")

    def test_empty_transcript_is_rejected(self):
        response = self.client.post(
            "/api/parse-recipe",
            headers=self.headers,
            json={"transcript": "   "},
        )

        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.json()["detail"], "A transcrição enviada está vazia.")

    def test_missing_gemini_configuration_is_reported(self):
        with patch.dict(os.environ, {"GEMINI_API_KEY": ""}, clear=False):
            response = self.client.post(
                "/api/parse-recipe",
                headers=self.headers,
                json={"transcript": "Misture os ingredientes."},
            )

        self.assertEqual(response.status_code, 503)
        self.assertEqual(
            response.json()["detail"],
            "O serviço de IA ainda não foi configurado.",
        )

    def test_unified_endpoint_returns_recipes(self):
        recipe = main.RecipeResponse(
            recipes=[
                main.RecipeDTO(
                    title="Massa simples",
                    summary="Uma massa rápida.",
                    tags=["Rápido"],
                    prep_time_minutes=10,
                    servings=2,
                    ingredients=[],
                    instructions=[],
                )
            ]
        )

        mock_response = unittest.mock.Mock(parsed=recipe)
        mock_client = unittest.mock.Mock()
        mock_client.models.generate_content.return_value = mock_response

        with patch.object(main, "get_gemini_client", return_value=mock_client):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://youtu.be/abcdefghijk", "language": "en"},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["recipes"][0]["title"], "Massa simples")
        contents = mock_client.models.generate_content.call_args.kwargs["contents"]
        self.assertEqual(
            contents.parts[0].file_data.file_uri,
            "https://youtu.be/abcdefghijk",
        )
        self.assertIn("in English", contents.parts[1].text)

    def test_unsupported_recipe_language_is_rejected(self):
        response = self.client.post(
            "/api/import-recipe",
            headers=self.headers,
            json={"url": "https://youtu.be/abcdefghijk", "language": "es"},
        )

        self.assertEqual(response.status_code, 422)

    def test_quota_exhaustion_returns_429(self):
        mock_client = unittest.mock.Mock()
        mock_client.models.generate_content.side_effect = genai_errors.ClientError(
            429,
            {"error": {"message": "Quota exceeded", "status": "RESOURCE_EXHAUSTED"}},
        )

        with patch.object(main, "get_gemini_client", return_value=mock_client):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://youtu.be/abcdefghijk"},
            )

        self.assertEqual(response.status_code, 429)
        self.assertIn("cota gratuita", response.json()["detail"])


if __name__ == "__main__":
    unittest.main()
