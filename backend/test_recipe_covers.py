import base64
import json
import os
import unittest
from unittest.mock import patch, MagicMock
from fastapi import HTTPException
from backend.recipe_covers import CoverRequest, cover_prompt, generate_cover, reserve_cover


class CoverTests(unittest.TestCase):
    def setUp(self):
        self.recipe = CoverRequest(title='Bolo', ingredients='farinha, ovos', instructions='Assar')
        self.env = patch.dict(os.environ, {'CLOUDFLARE_ACCOUNT_ID': 'a'*32,
            'CLOUDFLARE_API_TOKEN':'test', 'MESA_COVERS_FREE_PLAN_CONFIRMED':'true',
            'SUPABASE_URL':'https://example.test', 'SUPABASE_PUBLISHABLE_KEY':'test-publishable'})
        self.env.start()
        self.addCleanup(self.env.stop)

    def test_disabled_does_not_reserve_or_call_provider(self):
        with patch.dict(os.environ, {'MESA_COVERS_FREE_PLAN_CONFIRMED':'false'}), patch('backend.recipe_covers.reserve_cover') as reserve:
            with self.assertRaises(HTTPException): generate_cover(self.recipe, 'user')
            reserve.assert_not_called()

    def test_quota_blocks_provider(self):
        with patch('backend.recipe_covers.reserve_cover', side_effect=HTTPException(429, 'cover_user_limit')), patch('backend.recipe_covers.urlopen') as call:
            with self.assertRaises(HTTPException): generate_cover(self.recipe, 'user')
            call.assert_not_called()

    def test_success_and_prompt_budget(self):
        image = base64.b64encode(b'\xff\xd8\xfftest').decode()
        response = MagicMock()
        response.__enter__.return_value.read.return_value = json.dumps({'success':True,'result':{'image':image}}).encode()
        with patch('backend.recipe_covers.reserve_cover'), patch('backend.recipe_covers.urlopen', return_value=response) as call:
            self.assertEqual(generate_cover(self.recipe, 'user')['image_base64'], image)
            payload = json.loads(call.call_args.args[0].data)
            self.assertEqual(payload['steps'], 4)
            self.assertIn('90 degrees', payload['prompt'])
        self.assertLessEqual(len(cover_prompt(CoverRequest(title='x'*160, ingredients='x'*800, instructions='x'*600))),2048)

    def test_yakisoba_prompt_prioritizes_finished_full_dish(self):
        prompt = cover_prompt(CoverRequest(
            title='Yakisoba',
            ingredients='macarrão para yakisoba, brócolis, cenoura, repolho, frango, carne, shoyu',
            instructions='Cozinhe o macarrão e salteie com os legumes, carnes e molho.',
        ))
        self.assertIn('meal-sized portion', prompt)
        self.assertIn('broccoli, carrot', prompt)
        self.assertIn('chicken and beef', prompt)
        self.assertIn('not resemble plain spaghetti', prompt)
        self.assertIn('camera at 90 degrees', prompt)

    def test_invalid_image_is_not_returned(self):
        response = MagicMock()
        response.__enter__.return_value.read.return_value = b'{"success":true,"result":{"image":"bm90IGltYWdl"}}'
        with patch('backend.recipe_covers.reserve_cover'), patch('backend.recipe_covers.urlopen', return_value=response):
            with self.assertRaises(HTTPException): generate_cover(self.recipe, 'user')

    def test_reservation_fails_closed(self):
        response = MagicMock()
        response.__enter__.return_value.read.return_value = b'null'
        with patch('backend.recipe_covers.urlopen', return_value=response):
            with self.assertRaises(HTTPException) as error: reserve_cover('user')
            self.assertEqual(error.exception.status_code, 503)

    def test_reservation_uses_user_session_without_admin_key(self):
        response = MagicMock()
        response.__enter__.return_value.read.return_value = b'"reserved"'
        with patch('backend.recipe_covers.urlopen', return_value=response) as call:
            reserve_cover('user-jwt')
        request = call.call_args.args[0]
        self.assertEqual(request.data, b'{}')
        self.assertEqual(request.get_header('Authorization'), 'Bearer user-jwt')
        self.assertEqual(request.get_header('Apikey'), 'test-publishable')


class CoverEndpointTests(unittest.TestCase):
    def test_authentication_required_before_generation(self):
        from fastapi.testclient import TestClient
        from backend.main import app
        with patch.dict(os.environ, {"MESA_API_KEY": "test"}), patch("backend.main.generate_cover") as generate:
            client = TestClient(app)
            payload = {"title": "Cake", "ingredients": "Eggs"}
            self.assertEqual(client.post("/api/recipe-cover", json=payload).status_code, 401)
            self.assertEqual(client.post("/api/recipe-cover", json=payload,
                headers={"X-API-Key": "test"}).status_code, 401)
            generate.assert_not_called()

    def test_invalid_input_rejected_before_generation(self):
        from fastapi.testclient import TestClient
        from backend.main import app
        with patch.dict(os.environ, {"MESA_API_KEY": "test"}), patch("backend.main.generate_cover") as generate:
            response = TestClient(app).post("/api/recipe-cover", json={"title":"x"*161,"ingredients":"eggs"},
                headers={"X-API-Key":"test"})
            self.assertEqual(response.status_code, 422)
            generate.assert_not_called()
