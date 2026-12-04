import http from 'k6/http';
import { check } from 'k6';

const BASE = __ENV.BASE_URL || 'http://localhost:8091';

// Node drill: 7 minutes of steady traffic by default (set DRILL_DURATION to shorten it for the demo).
// agent-0 is stopped at ~1:00 and started at ~4:30.
// Pass/fail (ADR): /health failures under 1%. /api/incidents is measured separately
// because it depends on CoreDNS, which runs only on agent-0.
const DURATION = __ENV.DRILL_DURATION || '7m';

export const options = {
  scenarios: {
    health: { executor: 'constant-arrival-rate', exec: 'health', rate: 5, timeUnit: '1s',
              duration: DURATION, preAllocatedVUs: 20, maxVUs: 60 },
    incidents: { executor: 'constant-arrival-rate', exec: 'incidents', rate: 1, timeUnit: '1s',
                 duration: DURATION, preAllocatedVUs: 5, maxVUs: 20 },
  },
  thresholds: {
    'http_req_failed{scenario:health}': ['rate<0.01'],
    'http_req_failed{scenario:incidents}': ['rate<1'],
  },
};

export function health() {
  check(http.get(`${BASE}/health`, { timeout: '10s' }), { 'health 200': (r) => r.status === 200 });
}

export function incidents() {
  check(http.get(`${BASE}/api/incidents`, { timeout: '10s' }), { 'incidents 200': (r) => r.status === 200 });
}
