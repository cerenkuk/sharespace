import unittest
from fastapi.testclient import TestClient
from app import app

class IntentContractTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)

    def test_health_and_supported_category_slugs(self):
        self.assertEqual(self.client.get('/health').status_code, 200)
        for query, slug in [('kamp çadırı', 'kamp-outdoor'), ('kamera lens', 'fotograf-kamera'),
                            ('matkap tamir', 'el-aletleri'), ('projeksiyon konsol', 'elektronik'),
                            ('bisiklet kayak', 'spor-hobi'), ('masa sandalye', 'ev-etkinlik')]:
            with self.subTest(query=query):
                response = self.client.post('/extract-intent', json={'query': query})
                self.assertEqual(response.status_code, 200)
                self.assertEqual(response.json()['categorySlug'], slug)

    def test_budget_duration_and_city_are_extracted(self):
        response = self.client.post('/extract-intent', json={'query': 'Ankara kamp için 2 gün 250,50 TL'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['maxDailyBudget'], 250.50)
        self.assertEqual(data['durationDays'], 2)
        self.assertEqual(data['city'], 'Ankara')
        self.assertIn('kamp', data['keywords'])

    def test_unknown_query_has_no_invented_category(self):
        data = self.client.post('/extract-intent', json={'query': 'zzzzzz'}).json()
        self.assertIsNone(data['categorySlug'])
        self.assertIsNone(data['maxDailyBudget'])
        self.assertEqual(self.client.post('/extract-intent', json={}).status_code, 422)

if __name__ == '__main__':
    unittest.main()
