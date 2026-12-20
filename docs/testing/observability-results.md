# Observability Validation

> Historical run. See the [current acceptance record](final-acceptance.md) for the Sentinel deployment at `cc43aff`. Evidence paths below refer to operator files outside Git.

## Components

- Prometheus 3.5.4
- Grafana 13.4.0
- Alertmanager 0.34.1
- Redis Exporter 1.86.0
- Blackbox Exporter 0.30.0

## Implementation

- Direct application metrics collection.
- Redis server metrics collection.
- HTTP endpoint availability probes.
- Persistent Prometheus and Grafana storage.
- Automatically provisioned Grafana dashboards.
- Seven Prometheus alert rules.
- Docker log rotation.
- Process-level CPU and memory monitoring.

## Results

| Test | Result |
|---|---|
| Prometheus targets | 8/8 UP |
| Blackbox endpoints | 3/3 UP |
| Redis connectivity | PASS |
| Alert rule validation | 7/7 PASS |
| Application failure detection | PASS |
| Alertmanager receives firing alert | PASS |
| Service availability during replica failure | PASS |
| Alert resolution after recovery | PASS |
| Grafana dashboard provisioning | 3 dashboards |
| Final application smoke tests | PASS |

## Dashboards

- Application Overview
- Redis Overview
- Infrastructure and Availability

## Resource Usage

An observed low-load snapshot showed approximately
538 MiB of memory usage across nine containers.

The monitoring components consumed approximately 396 MiB.

These values are not peak resource requirements.

## Limitations

- External alert notification receivers are not configured.
- Monitoring components are not highly available.
- Blackbox probes originate inside the Docker network.
- Logs are inspected using Docker CLI.
- Centralized log collection is not implemented.
- Continuous host and container resource monitoring is not implemented.
- CPU and memory dashboards represent application processes.
- Alert thresholds require further workload-based validation.

## Evidence

- evidence/monitoring/
- evidence/alerting/
