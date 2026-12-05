import http from 'k6/http';
import { check } from 'k6';

const BASE = __ENV.BASE_URL || 'http://localhost:8091';

// Demo only: climb from our baseline (8 req/s) to 3x (24 req/s) over 60 s, then hold 3x
// for 90 s. Ramping gives the HPA time to add Flask copies before the peak, like real
// traffic growth. No custom timeout, same as the graded test (stepped.js).
export const options = {
  scenarios: {
    load: {
      executor: 'ramping-arrival-rate',
      startRate: 8,
      timeUnit: '1s',
      preAllocatedVUs: 20,
      maxVUs: 60,
      stages: [
        { target: 24, duration: '60s' },
        { target: 24, duration: '90s' },
      ],
    },
  },
  thresholds: { http_req_failed: ['rate<0.01'] },
};

export default function () {
  check(http.get(`${BASE}/api/incidents`), { 'incidents 200': (r) => r.status === 200 });
}
