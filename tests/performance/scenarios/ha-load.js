import mixed, { options as original } from '/tests/mixed.js';
import { sleep } from 'k6';

export const options = {
  discardResponseBodies: true,
  scenarios: { mixed: { executor: 'constant-vus', vus: 50, duration: '5m', gracefulStop: '35s' } },
  summaryTrendStats: ['avg','med','p(95)','p(99)','max'],
  thresholds: {
    http_req_failed: original.thresholds.http_req_failed,
    checks: original.thresholds.checks,
    http_req_duration: original.thresholds.http_req_duration,
  },
};

export default function () {
  mixed();
  if (__VU === 1 && __ITER % 5 === 0) console.log('HA_PROGRESS', __ITER);
  sleep(1);
}

export function handleSummary(data) {
  const m = data.metrics;
  const failed = m.http_req_failed.values;
  const duration = m.http_req_duration.values;
  const report = {
    requests: m.http_reqs.values.count,
    http_failed: failed.passes,
    http_success: failed.fails,
    error_percent: failed.rate * 100,
    failed_checks: m.checks.values.fails,
    p95_ms: duration['p(95)'],
    p99_ms: duration['p(99)'],
    thresholds: Object.fromEntries(['http_req_failed','checks','http_req_duration'].map(k=>[k,m[k].thresholds]))
  };
  return {stdout: JSON.stringify(report,null,2)+'\n',
    '/results/report.json': JSON.stringify(report,null,2),
    '/results/summary.json': JSON.stringify(data,null,2)};
}
