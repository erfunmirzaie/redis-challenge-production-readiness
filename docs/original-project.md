# Shop Catalog

سرویس کاتالوگ محصول و سبد خرید با .NET 10 و Redis.

- **محصول:** خواندن cache-aside. ابتدا Redis بررسی می‌شود و در صورت miss از origin خوانده می‌شود. origin یک پایگاه داده شبیه‌سازی‌شده با latency و سقف همزمانی قابل تنظیم است.
- **سبد خرید:** فقط در Redis نگه داشته می‌شود.

## پیش‌نیاز و اجرا

- .NET SDK 10
- Redis

```bash
dotnet build
dotnet test      # به سرویس بیرونی نیاز ندارد
dotnet run --project src/Shop.Catalog
```

## اتصال به کلاستر

همه حالت‌ها با همان کلید `Redis:ConnectionString` تنظیم می‌شوند:

| حالت | مثال |
|---|---|
| تک‌نود | `redis1:6379` |
| Redis Cluster | `redis1:6379,redis2:6379,redis3:6379` (بقیه نودها خودکار پیدا می‌شوند) |
| Sentinel | `sentinel1:26379,sentinel2:26379,serviceName=mymaster` |

در Redis Cluster فقط database شماره ۰ وجود دارد. اگر ACL دارید، `Redis:User` و `Redis:Password` را تنظیم کنید.

## API

| درخواست | توضیح |
|---|---|
| `GET /api/products/{id}` | محصول با شناسه ۱ تا `Origin:ProductCount` |
| `GET /api/carts/{userId}` | سبد کاربر |
| `PUT /api/carts/{userId}/items/{productId}` | بدنه: `{"quantity": 2}` |
| `DELETE /api/carts/{userId}` | حذف سبد |

## پیکربندی

همه تنظیمات از `appsettings.json` خوانده می‌شود. هر مقدار را می‌توان بدون تغییر فایل با متغیر محیطی override کرد؛ جداکننده بخش‌ها `__` است، مثل `App__ShutdownTimeoutSeconds=60`.

رمزها را در `appsettings.json` نگذارید و از متغیر محیطی یا ابزار مدیریت secret بدهید.

## endpointهای عملیاتی

| مسیر | کاربرد |
|---|---|
| `GET /health/live` | زنده بودن پروسه؛ به سرویس بیرونی وابسته نیست |
| `GET /health/ready` | آماده بودن برای ترافیک؛ وضعیت وابستگی را بررسی می‌کند و در صورت خرابی 503 می‌دهد |
| `GET /metrics` | متریک‌ها با فرمت Prometheus (مسیر با `App:MetricsPath` قابل تغییر است) |

## لاگ

لاگ‌ها به صورت JSON روی stdout نوشته می‌شوند. هدر `X-Correlation-ID` اگر در درخواست باشد استفاده می‌شود و در غیر این صورت ساخته می‌شود؛ مقدار آن در پاسخ برمی‌گردد و در فیلد `Scopes[].CorrelationId` لاگ می‌آید.

## میزبانی

برنامه بدون تغییر کد این حالت‌ها را پشتیبانی می‌کند: اجرای مستقیم، کانتینر، Kubernetes، systemd، Windows Service و IIS (خروجی `dotnet publish` شامل `web.config` است). آدرس گوش دادن با `Urls` تنظیم می‌شود و پیش‌فرض آن `http://0.0.0.0:8080` است.

با `SIGTERM` برنامه به صورت مرتب متوقف می‌شود. سقف زمان توقف با `App:ShutdownTimeoutSeconds` تنظیم می‌شود.

## تنظیمات

| کلید | پیش‌فرض | توضیح |
|---|---|---|
| `Redis:ConnectionString` | `localhost:6379` | فهرست `host:port` جداشده با کاما؛ بخش «اتصال به کلاستر» را ببینید |
| `Redis:User` | خالی | نام کاربر ACL |
| `Redis:Password` | خالی | رمز Redis |
| `Redis:UseSsl` | `false` | اتصال TLS |
| `Redis:Database` | `0` | شماره database |
| `Redis:KeyPrefix` | `shop:` | پیشوند کلیدها |
| `Redis:ConnectTimeoutMs` | `5000` | timeout اتصال |
| `Redis:CommandTimeoutMs` | `5000` | timeout هر دستور |
| `Redis:ConnectRetry` | `3` | تعداد تلاش برای اتصال |
| `Redis:KeepAliveSeconds` | `60` | فاصله keep-alive |
| `Redis:AbortOnConnectFail` | `false` | اگر `true` باشد و Redis در دسترس نباشد، برنامه بالا نمی‌آید |
| `Redis:RequiredForReadiness` | `true` | اگر `false` باشد، قطع Redis در `/health/ready` به صورت Degraded با کد 200 گزارش می‌شود |
| `Cache:ProductTtlSeconds` | `60` | TTL محصول در cache |
| `Cache:FailOpen` | `false` | اگر `true` باشد، با خطای Redis خواندن از origin ادامه پیدا می‌کند؛ در غیر این صورت 503 برمی‌گردد |
| `Origin:LatencyMs` | `50` | latency شبیه‌سازی‌شده؛ بدون restart اعمال می‌شود |
| `Origin:MaxConcurrency` | `20` | سقف خواندن همزمان از origin |
| `Origin:QueueTimeoutMs` | `2000` | حداکثر انتظار برای نوبت origin؛ بعد از آن 503 |
| `Origin:ProductCount` | `10000` | تعداد محصولات |
| `Origin:DescriptionBytes` | `512` | اندازه توضیحات هر محصول |
| `Cart:TtlHours` | `24` | عمر سبد خرید |

## متریک‌های برنامه

علاوه بر متریک‌های HTTP (`http_request_duration_seconds`، `http_requests_received_total`) و runtime:

| متریک | برچسب |
|---|---|
| `app_build_info` | `service`, `version` |
| `catalog_cache_requests_total` | `result`: hit, miss, error |
| `catalog_origin_requests_total` | `result`: ok, pool_timeout |
| `catalog_origin_in_flight` | |
| `catalog_origin_duration_seconds` | |
| `cart_operations_total` | `operation`, `result` |
| `redis_connected` | |
| `redis_nodes_known` | |
| `redis_nodes_connected` | |
| `redis_connection_events_total` | `event`: failed, restored |
| `redis_operation_duration_seconds` | `operation` |
| `redis_operation_errors_total` | `operation`, `error`: timeout, connection, oom, readonly, auth, server, cluster_down, other |
