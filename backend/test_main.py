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
            {"MESA_API_KEY": self.api_key, "APIFY_API_TOKEN": "test-token"},
            clear=False,
        )
        self.environment.start()
        self.addCleanup(self.environment.stop)
        main.reset_apify_circuit_breaker()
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

    def test_tiktok_oembed_metadata_uses_author_and_caption(self):
        response = unittest.mock.MagicMock()
        response.length = None
        response.read.return_value = json.dumps({
            "title": "Recipe title and exact ingredient amounts",
            "author_name": "Mesa Chef",
        }).encode()
        response.__enter__.return_value = response

        with patch.object(main, "urlopen", return_value=response):
            title, description = main.fetch_tiktok_metadata(
                "https://www.tiktok.com/@mesa/video/1234567890123456789"
            )

        self.assertEqual(title, "Mesa Chef")
        self.assertEqual(description, "Recipe title and exact ingredient amounts")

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

    def test_youtube_transcript_complete_skips_full_video(self):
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

        mock_client = unittest.mock.Mock()

        evidence = main.VideoEvidence(platform="youtube", title="Pasta", transcript="Boil pasta and add sauce")
        with (
            patch.object(main, "get_gemini_client", return_value=mock_client),
            patch.object(main, "fetch_youtube_evidence", return_value=evidence),
            patch.object(main, "analyze_lightweight_video_evidence", return_value=recipe) as lightweight,
            patch.object(main, "analyze_youtube_video") as video_analyzer,
        ):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://youtu.be/abcdefghijk", "language": "en"},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["recipes"][0]["title"], "Massa simples")
        lightweight.assert_called_once_with(evidence, "en", mock_client)
        video_analyzer.assert_not_called()

    def test_youtube_incomplete_transcript_uses_full_video(self):
        partial = main.RecipeResponse(recipes=[], status="needs_input")
        complete = main.RecipeResponse(recipes=[main.RecipeDTO(
            title="Soup", summary="Warm", tags=[], prep_time_minutes=20, servings=2,
            ingredients=[main.IngredientDTO(amount="1", name="onion")],
            instructions=[main.InstructionStepDTO(number=1, text="Cook")],
        )])
        evidence = main.VideoEvidence(platform="youtube", transcript="Today we cook")
        mock_client = unittest.mock.Mock()
        with (
            patch.object(main, "get_gemini_client", return_value=mock_client),
            patch.object(main, "fetch_youtube_evidence", return_value=evidence),
            patch.object(main, "analyze_lightweight_video_evidence", return_value=partial),
            patch.object(main, "analyze_youtube_video", return_value=complete) as video_analyzer,
        ):
            response = self.client.post(
                "/api/import-recipe", headers=self.headers,
                json={"url": "https://youtu.be/abcdefghijk"},
            )
        self.assertEqual(response.status_code, 200)
        video_analyzer.assert_called_once_with(
            "https://youtu.be/abcdefghijk", evidence, "pt-BR", mock_client,
        )

    def test_youtube_without_transcript_goes_directly_to_video(self):
        evidence = main.VideoEvidence(platform="youtube", title="Recipe")
        complete = main.RecipeResponse(recipes=[])
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "fetch_youtube_evidence", return_value=evidence),
            patch.object(main, "analyze_lightweight_video_evidence", return_value=None),
            patch.object(main, "analyze_youtube_video", return_value=complete) as video_analyzer,
        ):
            response = self.client.post(
                "/api/import-recipe", headers=self.headers,
                json={"url": "https://youtu.be/abcdefghijk"},
            )
        self.assertEqual(response.status_code, 200)
        video_analyzer.assert_called_once()

    def test_tiktok_import_uses_apify_only_when_caption_is_insufficient(self):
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
            patch.object(main, "fetch_tiktok_metadata", return_value=("", "")),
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
        self.assertTrue(response.json()["used_apify"])

    def test_complete_tiktok_caption_skips_apify(self):
        recipe = main.RecipeResponse(
            recipes=[main.RecipeDTO(
                title="Panquecas", summary="Rápidas", tags=[], prep_time_minutes=10,
                servings=2,
                ingredients=[main.IngredientDTO(amount="2", name="ovos")],
                instructions=[main.InstructionStepDTO(number=1, text="Misture")],
            )]
        )
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "fetch_tiktok_metadata", return_value=("Chef", "2 ovos; misture")),
            patch.object(main, "analyze_recipe_content", return_value=recipe),
            patch.object(main, "analyze_tiktok_recipe") as analyzer,
        ):
            response = self.client.post(
                "/api/import-recipe", headers=self.headers,
                json={"url": "https://vm.tiktok.com/ZMexample/"},
            )
        self.assertEqual(response.status_code, 200)
        analyzer.assert_not_called()

    def test_tiktok_duration_limit_requests_alternative_input(self):
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "fetch_tiktok_metadata", return_value=("", "")),
            patch.object(main, "analyze_tiktok_recipe", side_effect=main.TikTokVideoTooLongError),
        ):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://vm.tiktok.com/ZMexample/"},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "needs_input")
        self.assertIn("video", response.json()["suggested_inputs"])

    def test_tiktok_file_size_limit_requests_alternative_input(self):
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "fetch_tiktok_metadata", return_value=("", "")),
            patch.object(main, "analyze_tiktok_recipe", side_effect=main.TikTokVideoTooLargeError),
        ):
            response = self.client.post(
                "/api/import-recipe",
                headers=self.headers,
                json={"url": "https://vt.tiktok.com/ZSexample/"},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "needs_input")

    def test_apify_quota_exhaustion_opens_fallback_and_disables_provider(self):
        with (
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "fetch_tiktok_metadata", return_value=("", "")),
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

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "needs_input")
        self.assertFalse(main.is_apify_available())

    def test_unsupported_recipe_language_is_rejected(self):
        response = self.client.post(
            "/api/import-recipe",
            headers=self.headers,
            json={"url": "https://youtu.be/abcdefghijk", "language": "es"},
        )

        self.assertEqual(response.status_code, 422)

    def test_empty_manual_content_is_rejected(self):
        response = self.client.post(
            "/api/import-content", headers=self.headers,
            json={"text": "", "image_data_urls": []},
        )
        self.assertEqual(response.status_code, 400)

    def test_local_video_requires_login(self):
        response = self.client.post(
            "/api/import-uploaded-video", headers=self.headers,
            json={"storage_path": "someone/video.mp4"},
        )
        self.assertEqual(response.status_code, 401)

    def test_recipe_website_uses_page_content(self):
        recipe = main.RecipeResponse(recipes=[main.RecipeDTO(
            title="Bolo", summary="Simples", tags=[], prep_time_minutes=30,
            servings=8,
            ingredients=[main.IngredientDTO(amount="2", name="ovos")],
            instructions=[main.InstructionStepDTO(number=1, text="Misture")],
        )])
        with (
            patch.object(main, "is_public_web_url", return_value=True),
            patch.object(main, "fetch_recipe_web_content", return_value=main.WebRecipeEvidence(
                structured_recipes=[{"@type": "Recipe", "name": "Bolo"}], visible_text="",
            )),
            patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()),
            patch.object(main, "analyze_recipe_content", return_value=recipe) as analyzer,
        ):
            response = self.client.post(
                "/api/import-recipe", headers=self.headers,
                json={"url": "https://recipes.example/bolo"},
            )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["recipes"][0]["title"], "Bolo")
        analyzer.assert_called_once()

    def test_schema_recipe_is_selected_from_graph(self):
        evidence = main.parse_web_recipe_evidence('''
            <html><script type="application/ld+json">
            {"@graph":[{"@type":"WebPage"},{"@type":"Recipe","name":"Bolo","recipeIngredient":["2 ovos"]}]}
            </script><body>Texto irrelevante</body></html>
        ''')
        self.assertEqual(len(evidence.structured_recipes), 1)
        self.assertEqual(evidence.structured_recipes[0]["name"], "Bolo")
        self.assertIn("Schema.org", evidence.prompt_text())

    def test_instagram_is_recognized_and_requests_user_media(self):
        with patch.object(main, "get_gemini_client", return_value=unittest.mock.Mock()):
            response = self.client.post(
                "/api/import-recipe", headers=self.headers,
                json={"url": "https://www.instagram.com/reel/ABC123/"},
            )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "needs_input")
        self.assertEqual(response.json()["source_kind"], "instagram_metadata")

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
