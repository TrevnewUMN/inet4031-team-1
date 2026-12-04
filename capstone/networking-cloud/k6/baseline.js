import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE = __ENV.BASE_URL || 'http://localhost:8091';

export const options = { vus: 5, duration: '2m' };

export default function () {
  check(http.get(`${BASE}/api/incidents`), { 'incidents 200': (r) => r.status === 200 });
  check(http.get(`${BASE}/health`), { 'health 200': (r) => r.status === 200 });
  sleep(1);
}
