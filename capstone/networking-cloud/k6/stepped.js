import http from 'k6/http';
import { check } from 'k6';

const BASE = __ENV.BASE_URL || 'http://localhost:8091';

// Baseline (baseline.js) was about 8 req/s. Steps: 1x, 2x, 3x, each held 3 minutes.
export const options = {
  scenarios: {
    stepped: {
      executor: 'ramping-arrival-rate',
      startRate: 8,
      timeUnit: '1s',
      preAllocatedVUs: 20,
      maxVUs: 60,
      stages: [
        { target: 8, duration: '3m' },
        { target: 16, duration: '30s' },
        { target: 16, duration: '3m' },
        { target: 24, duration: '30s' },
        { target: 24, duration: '3m' },
        { target: 0, duration: '30s' },
      ],
    },
  },
  thresholds: { http_req_failed: ['rate<0.01'] },
};

export default function () {
  check(http.get(`${BASE}/api/incidents`), { 'incidents 200': (r) => r.status === 200 });
}
