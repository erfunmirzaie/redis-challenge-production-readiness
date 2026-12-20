import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = 'http://127.0.0.1:8081';
const RATE = Number(__ENV.RATE || 10);
const DURATION = __ENV.DURATION || '30s';
const RUN_ID = __ENV.RUN_ID || 'local';

export const options = {

    discardResponseBodies: true,

    scenarios: {
        mixed: {
            executor: 'constant-arrival-rate',
            rate: RATE,
            timeUnit: '1s',
            duration: DURATION,
            preAllocatedVUs: 20,
            maxVUs: 100,
            gracefulStop: '10s',
        },
    },

    thresholds: {
        http_req_failed: ['rate<0.01'],
        http_req_duration: ['p(95)<500'],
        checks: ['rate>0.99'],
        dropped_iterations: ['count==0'],
    },
};

export default function () {

    // Approximately 80% product reads.
    if (Math.random() < 0.8) {

        const productId = Math.floor(Math.random() * 100) + 1;

        const response = http.get(
            `${BASE_URL}/api/products/${productId}`,
            { tags: { name: 'GET /api/products/:id' } }
        );

        check(response, {
            'product returned HTTP 200': r => r.status === 200,
        });

        return;
    }

    // Approximately 20% shopping cart transactions.
    const cartId = `k6-${RUN_ID}-${__VU}-${__ITER}`;

    const cartUrl = `${BASE_URL}/api/carts/${cartId}`;

    const write = http.put(
        `${cartUrl}/items/1`,
        JSON.stringify({ quantity: 3 }),
        {
            headers: { 'Content-Type': 'application/json' },
            tags: { name: 'PUT /api/carts/:id/items/:productId' },
        }
    );

    check(write, {
        'cart write returned HTTP 204': r => r.status === 204,
    });

    const read = http.get(cartUrl, {
        responseType: 'text',
        tags: { name: 'GET /api/carts/:id' },
    });

    check(read, {
        'cart read returned HTTP 200': r => r.status === 200,

        'cart data is correct': r => {
            try {
                const cart = r.json();

                return cart.items.some(
                    item => item.productId === 1 &&
                            item.quantity === 3
                );
            } catch (_) {
                return false;
            }
        },
    });

    const remove = http.del(cartUrl, null, {
        tags: { name: 'DELETE /api/carts/:id' },
    });

    check(remove, {
        'cart cleanup returned HTTP 204': r => r.status === 204,
    });
}
