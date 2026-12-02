import http from 'k6/http';
import { check } from 'k6';

const BASE = __ENV.BASE_URL || 'http://localhost:8091';

// Demo only: jump straight to 3x our baseline (about 24 req/s) for 2.5 minutes so the
// HPA visibly scales Flask up during the presentation. The graded test is stepped.js.
export const options = {
  scenarios: {
    load: {
      executor: 'constant-arrival-rate',
      rate: 24,
      timeUnit: '1s',
      duration: '2m30s',
      preAllocatedVUs: 20,
      maxVUs: 60,
    },
  },
  thresholds: { http_req_failed: ['rate<0.01'] },
};

export default function () {
  check(http.get(`${BASE}/api/incidents`, { timeout: '10s' }), { 'incidents 200': (r) => r.status === 200 });
}
