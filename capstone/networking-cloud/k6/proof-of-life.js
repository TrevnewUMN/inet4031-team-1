import http from 'k6/http';
import { check } from 'k6';

const BASE = __ENV.BASE_URL || 'http://localhost:8091';

// Proof of life after a rebuild: a light, steady 60-second run (about half our baseline rate).
export const options = {
  scenarios: {
    pol: { executor: 'constant-arrival-rate', rate: 4, timeUnit: '1s', duration: '60s', preAllocatedVUs: 5, maxVUs: 20 },
  },
  thresholds: { http_req_failed: ['rate<0.01'] },
};

export default function () {
  check(http.get(`${BASE}/health`, { timeout: '10s' }), { 'health 200': (r) => r.status === 200 });
}
