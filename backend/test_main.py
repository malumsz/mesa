import json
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

    def test_supported_tiktok_url_formats(self):
        valid_urls = [
            "https://www.tiktok.com/@mesa/video/1234567890123456789",
            "https://vm.tiktok.com/ZMexample/",
            "https://vt.tiktok.com/ZSexample/",
        ]

        for url in valid_urls:
            with self.subTest(url=url):
                self.assertTrue(main.is_tiktok_url(url))

        self.assertFalse(main.is_tiktok_url("http://vm.tiktok.com/ZMexample/"))
        self.assertFalse(main.is_tiktok_url("https://tiktok.example.com/video/123"))

    def test_tiktok_oembed_metadata_uses_title_as_description(self):
        response = unittest.mock.MagicMock()
        response.length = None
        response.read.return_value = json.dumps({
            "title": "Recipe title and exact ingredient amounts"
        }).encode()
        response.__enter__.return_value = response

        with patch.object(main, "urlopen", return_value=response):
            title, description = main.fetch_tiktok_metadata(
                "https://www.tiktok.com/@mesa/video/1234567890123456789"
            )

        self.assertEqual(title, "Recipe title and exact ingredient amounts")
        self.assertEqual(description, title)

    def test_apify_source_includes_description_and_duration(self):
        response = unittest.mock.MagicMock()
        response.read.return_value = json.dumps([{
            "videoDownloadNoWatermarkUrl": "https://v16m.tiktokcdn-us.com/video.mp4",
            "description": "2 eggs, 100 g flour and 1 cup milk",
            "videoDurationMs": 60_000,
        }]).encode()
        response.__enter__.return_value = response

        with (
            patch.dict(os.environ, {"APIFY_API_TOKEN": "test-token"}, clear=False),
            patch.object(main, "urlopen", return_value=response),
        ):
            source = main.fetch_apify_tiktok_source(
                "https://www.tiktok.com/@mesa/video/1234567890123456789"
            )

        self.assertEqual(source.duration_seconds, 60)
        self.assertEqual(source.description, "2 eggs, 100 g flour and 1 cup milk")
        self.assertEqual(source.title, source.description)

    def test_apify_rejects_video_longer_than_three_minutes(self):
        response = unittest.mock.MagicMock()
        response.read.return_value = json.dumps([{
            "videoDownloadUrl": "https://v16m.tiktokcdn.com/video.mp4",
            "videoDurationMs": 181_000,
        }]).encode()
        response.__enter__.return_value = response

        with (
            patch.dict(os.environ, {"APIFY_API_TOKEN": "test-token"}, clear=False),
            patch.object(main, "urlopen", return_value=response),
        ):
            with self.assertRaises(main.TikTokVideoTooLongError):
                main.fetch_apify_tiktok_source(
                    "https://www.tiktok.com/@mesa/video/1234567890123456789"
                )

    def test_apify_rejects_untrusted_download_host(self):
        response = unittest.mock.MagicMock()
        response.read.return_value = json.dumps([{
            "videoDownloadUrl": "https://malicious.example/video.mp4",
            "videoDurationMs": 60_000,
        }]).encode()
        response.__enter__.return_value = response

        with (
            patch.dict(os.environ, {"APIFY_API_TOKEN": "test-token"}, clear=False),
            patch.object(main, "urlopen", return_value=response),
        ):
            with self.assertRaises(main.TikTokProviderUnavailableError):
                main.fetch_apify_tiktok_source(
                    "https://www.tiktok.com/@mesa/video/1234567890123456789"
                )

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

    def test_tiktok_import_uses_file_pipeline(self):
        recipe = main.RecipeResponse(
            recipes=[
                main.RecipeDTO(
                    title="TikTok recipe",
                    summary="Imported from a public video.",
                    tags=["Quick"],
                    prep_time_minutes=15,
                    servings=2,
                    ingredients=[],
                    instructions=[],
                )
            ]
        )
        mock_client = unittest.mock.Mock()

        with (
            patch.object(main, "get_gemini_client", return_value=mock_client),
            patch.object(main, "analyze_tiktok_recipe", return_value=recipe) as analyzer,
        ):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={
                    "url": "https://www.tiktok.com/@mesa/video/1234567890123456789",
                    "language": "en",
                },
            )

        self.assertEqual(response.status_code, 200)
        analyzer.assert_called_once_with(
            "https://www.tiktok.com/@mesa/video/1234567890123456789",
            "en",
            mock_client,
        )

    def test_tiktok_duration_limit_returns_422(self):
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "analyze_tiktok_recipe", side_effect=main.TikTokVideoTooLongError),
        ):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://vm.tiktok.com/ZMexample/"},
            )

        self.assertEqual(response.status_code, 422)
        self.assertIn("3 minutos", response.json()["detail"])

    def test_tiktok_file_size_limit_returns_413(self):
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "analyze_tiktok_recipe", side_effect=main.TikTokVideoTooLargeError),
        ):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://vt.tiktok.com/ZSexample/"},
            )

        self.assertEqual(response.status_code, 413)
        self.assertIn("100 MB", response.json()["detail"])

    def test_apify_quota_exhaustion_returns_429(self):
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(
                main,
                "analyze_tiktok_recipe",
                side_effect=main.TikTokProviderQuotaError,
            ),
        ):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://vm.tiktok.com/ZMexample/"},
            )

        self.assertEqual(response.status_code, 429)
        self.assertIn("TikTok", response.json()["detail"])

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
