# Deployment Automation Validation

> Historical run. See the [current acceptance record](final-acceptance.md) for the Sentinel deployment at `cc43aff`. Evidence paths below refer to operator files outside Git.

## Objective

Provide repeatable deployment and independent environment
verification using Docker Compose.

## Automation

- scripts/setup/bootstrap.sh
- scripts/validation/verify-lab.sh
- scripts/deployment/capture-deployment-state.sh

## Results

| Validation | Result |
|---|---|
| Host prerequisites | PASS |
| Compose configuration | PASS |
| Existing configuration preservation | PASS |
| Existing image preservation | PASS |
| Container identity preservation | PASS |
| Redis volume preservation | PASS |
| Running containers | 9/9 |
| Prometheus targets | 8/8 |
| Blackbox probes | 3/3 |
| Application smoke tests | PASS |

## Limitations

- A clean independent host installation remains unverified.
- External image repositories must be accessible or
  images must be prepared locally.
- GitLab Runner registration requires manual configuration.
- The environment targets Linux AMD64.

## Evidence

- evidence/automation/state-before.txt
- evidence/automation/state-after.txt
- evidence/automation/containers-before.txt
- evidence/automation/containers-after.txt
