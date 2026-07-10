import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  stages: [
    { duration: '30s', target: 100 },  // ramp up to 100 users
    { duration: '1m', target: 1000 },  // ramp up to 1000 users
    { duration: '30s', target: 0 },    // scale down to 0
  ],
  thresholds: {
    http_req_duration: ['p(95)<200', 'p(99)<500'], // 95% of requests must complete below 200ms
    http_req_failed: ['rate<0.01'],               // error rate must be less than 1%
  },
};

const BASE_URL = 'http://localhost:8080/api/v1';

export default function () {
  // 1. Login
  const loginRes = http.post(`${BASE_URL}/auth/login`, JSON.stringify({
    email: 'user@shoofha.com',
    password: 'secure_password_123'
  }), {
    headers: { 'Content-Type': 'application/json' },
  });

  check(loginRes, {
    'login status is 200': (r) => r.status === 200,
    'has token': (r) => r.json().accessToken !== undefined,
  });

  const token = loginRes.json().accessToken;
  const authHeaders = {
    'Content-Type': 'application/json',
    'Authorization': `Bearer ${token}`
  };

  // 2. Product Feed
  const feedRes = http.get(`${BASE_URL}/products?page=1&perPage=20`, { headers: authHeaders });
  check(feedRes, {
    'feed status is 200': (r) => r.status === 200,
  });

  // 3. Cart View
  const cartRes = http.get(`${BASE_URL}/cart`, { headers: authHeaders });
  check(cartRes, {
    'cart status is 200': (r) => r.status === 200,
  });

  // 4. Store Profile
  const storeRes = http.get(`${BASE_URL}/stores?page=1&perPage=5`, { headers: authHeaders });
  check(storeRes, {
    'stores status is 200': (r) => r.status === 200,
  });

  sleep(1);
}
