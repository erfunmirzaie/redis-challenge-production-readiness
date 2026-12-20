#!/usr/bin/env python3

import json
from pathlib import Path

OUTPUT = Path("observability/grafana/dashboards")
OUTPUT.mkdir(parents=True, exist_ok=True)

DATASOURCE = {"type": "prometheus", "uid": "prometheus"}


def panel(title, query, unit="short", kind="timeseries",
          legend="{{instance}}"):

    return {
        "title": title,
        "type": kind,
        "datasource": DATASOURCE,
        "fieldConfig": {
            "defaults": {"unit": unit},
            "overrides": [],
        },
        "options": {
            "reduceOptions": {
                "calcs": ["lastNotNull"],
                "values": False,
            },
        } if kind == "stat" else {},
        "targets": [
            {
                "refId": "A",
                "datasource": DATASOURCE,
                "expr": query,
                "legendFormat": legend,
                "instant": kind == "stat",
                "range": kind != "stat",
            }
        ],
    }


def dashboard(uid, title, panels):

    for i, p in enumerate(panels):
        p["id"] = i + 1
        p["gridPos"] = {
            "x": (i % 2) * 12,
            "y": (i // 2) * 8,
            "w": 12,
            "h": 8,
        }

    data = {
        "uid": uid,
        "title": title,
        "tags": ["shop-catalog"],
        "schemaVersion": 39,
        "version": 1,
        "editable": False,
        "refresh": "15s",
        "time": {"from": "now-15m", "to": "now"},
        "panels": panels,
    }

    path = OUTPUT / f"{uid}.json"
    path.write_text(json.dumps(data, indent=2) + "\n")
    print(f"Generated: {path}")


APP = 'job="shop-catalog"'
API = 'job="shop-catalog",endpoint=~"/api/.*"'


dashboard("shop-application", "Shop Catalog - Application", [

    panel("Healthy Application Replicas",
          f'sum(up{{{APP}}}) or vector(0)',
          kind="stat"),

    panel("API Requests per Second",
          f'sum(rate(http_requests_received_total{{{API}}}[2m]))',
          "reqps"),

    panel("HTTP 5xx Error Ratio",
          f'(sum(rate(http_requests_received_total{{{API},code=~"5.."}}[2m])) or vector(0)) / clamp_min(sum(rate(http_requests_received_total{{{API}}}[2m])), 0.001)',
          "percentunit"),

    panel("P95 API Latency",
          f'histogram_quantile(0.95, sum by (le)(rate(http_request_duration_seconds_bucket{{{API}}}[2m])))',
          "s"),

    panel("Requests by HTTP Status",
          f'sum by (code)(rate(http_requests_received_total{{{API}}}[2m]))',
          "reqps", legend="{{code}}"),

    panel("Cart Operations per Second",
          f'sum by (operation)(rate(cart_operations_total{{{APP}}}[2m]))',
          "ops", legend="{{operation}}"),

])


dashboard("shop-redis", "Shop Catalog - Redis", [

    panel("Redis Status",
          'redis_up{job="redis"}',
          kind="stat"),

    panel("Redis Connected Clients",
          'redis_connected_clients{job="redis"}'),

    panel("Redis Memory Usage",
          'redis_memory_used_bytes{job="redis"}',
          "bytes"),

    panel("Redis Commands per Second",
          'rate(redis_commands_processed_total{job="redis"}[2m])',
          "ops"),

    panel("Redis Keyspace Hit Ratio",
          'rate(redis_keyspace_hits_total{job="redis"}[2m]) / (rate(redis_keyspace_hits_total{job="redis"}[2m]) + rate(redis_keyspace_misses_total{job="redis"}[2m]))',
          "percentunit"),

    panel("Application Cache Hit Ratio",
          f'sum(rate(catalog_cache_requests_total{{{APP},result="hit"}}[2m])) / sum(rate(catalog_cache_requests_total{{{APP}}}[2m]))',
          "percentunit"),

    panel("Application Redis Connectivity",
          f'redis_connected{{{APP}}}'),

    panel("Redis Operation P95 Latency",
          f'histogram_quantile(0.95, sum by (le)(rate(redis_operation_duration_seconds_bucket{{{APP}}}[2m])))',
          "s"),

])


dashboard("shop-infrastructure", "Shop Catalog - Infrastructure", [

    panel("Application Process CPU Usage",
          f'rate(process_cpu_seconds_total{{{APP}}}[2m]) * 100',
          "percent"),

    panel("Application Process Memory Usage",
          f'process_working_set_bytes{{{APP}}}',
          "bytes"),

    panel("Healthy Prometheus Targets",
          'sum(up)',
          kind="stat"),

    panel("Active Firing Alerts",
          'sum(ALERTS{alertstate="firing"}) or vector(0)',
          kind="stat"),

    panel("Endpoint Probe Status",
          'probe_success{job="blackbox"}'),

    panel("Endpoint Response Time",
          'probe_duration_seconds{job="blackbox"}',
          "s"),

    panel("Endpoint Availability - Last 15 Minutes",
          'avg_over_time(probe_success{job="blackbox"}[15m])',
          "percentunit"),

    panel("Application Replica Status",
          f'up{{{APP}}}'),

])
