import type { APIGatewayProxyEventV2 } from 'aws-lambda';
import { handler } from '../src/handlers/index';

jest.mock('@aws-lambda-powertools/logger');
jest.mock('@aws-lambda-powertools/metrics');

// Mock fetch globally
const mockFetch = jest.fn();
global.fetch = mockFetch;

function makeEvent(overrides: Partial<APIGatewayProxyEventV2> = {}): APIGatewayProxyEventV2 {
  return {
    version: '2.0',
    routeKey: 'GET /v1/audit',
    rawPath: '/v1/audit',
    rawQueryString: '',
    headers: { authorization: 'Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1c2VyLTEyMyIsInJvbGVzIjpbIlJPTEVfQURNSU4iXSwiZXhwIjo5OTk5OTk5OTk5fQ.test' },
    requestContext: {
      accountId: '123',
      apiId: 'test',
      domainName: 'test',
      domainPrefix: 'test',
      http: { method: 'GET', path: '/v1/audit', protocol: 'HTTP/1.1', sourceIp: '1.2.3.4', userAgent: 'test' },
      requestId: 'test-request',
      routeKey: 'GET /v1/audit',
      stage: '$default',
      time: '',
      timeEpoch: 0,
    },
    isBase64Encoded: false,
    ...overrides,
  };
}

describe('audit-query handler', () => {
  beforeEach(() => {
    jest.clearAllMocks();
    process.env['OPENSEARCH_ENDPOINT'] = 'http://opensearch:9200';
    process.env['OPENSEARCH_INDEX']    = 'ums-audit';
    process.env['JWT_SECRET']          = 'change-me-in-production-must-be-at-least-256-bits-long';
  });

  it('returns 401 when no Authorization header', async () => {
    const event = makeEvent({ headers: {} });
    const result = await handler(event);
    expect(result.statusCode).toBe(401);
  });

  it('returns 403 when user lacks ADMIN role', async () => {
    // JWT with ROLE_MEMBER only — manually crafted base64
    const payload = Buffer.from(JSON.stringify({
      sub: 'user-123',
      roles: ['ROLE_MEMBER'],
      exp: Math.floor(Date.now() / 1000) + 3600,
    })).toString('base64url');
    const token = `header.${payload}.signature`;
    const event = makeEvent({ headers: { authorization: `Bearer ${token}` } });
    const result = await handler(event);
    expect(result.statusCode).toBe(403);
  });

  it('queries OpenSearch and returns results for ADMIN user', async () => {
    const adminPayload = Buffer.from(JSON.stringify({
      sub: 'admin-123',
      roles: ['ROLE_ADMIN'],
      exp: Math.floor(Date.now() / 1000) + 3600,
    })).toString('base64url');
    const token = `header.${adminPayload}.signature`;

    mockFetch.mockResolvedValue({
      ok: true,
      json: async () => ({
        hits: {
          total: { value: 2 },
          hits: [
            { _source: { eventType: 'USER_CREATED', userId: 'u1', eventTimestamp: '2024-01-01T00:00:00Z' } },
            { _source: { eventType: 'ROLE_ASSIGNED', userId: 'u2', eventTimestamp: '2024-01-02T00:00:00Z' } },
          ],
        },
      }),
    } as Response);

    const event = makeEvent({ headers: { authorization: `Bearer ${token}` } });
    const result = await handler(event);

    expect(result.statusCode).toBe(200);
    const body = JSON.parse(result.body as string);
    expect(body.total).toBe(2);
    expect(body.items).toHaveLength(2);
  });

  it('accepts userId and eventType query filters', async () => {
    const adminPayload = Buffer.from(JSON.stringify({
      sub: 'admin-123', roles: ['ROLE_ADMIN'],
      exp: Math.floor(Date.now() / 1000) + 3600,
    })).toString('base64url');

    mockFetch.mockResolvedValue({
      ok: true,
      json: async () => ({ hits: { total: { value: 0 }, hits: [] } }),
    } as Response);

    const event = makeEvent({
      headers: { authorization: `Bearer header.${adminPayload}.sig` },
      rawQueryString: 'userId=u1&eventType=USER_CREATED',
      queryStringParameters: { userId: 'u1', eventType: 'USER_CREATED' },
    });

    const result = await handler(event);
    expect(result.statusCode).toBe(200);

    // Verify OpenSearch was called with the filters in the query body
    const fetchCall = mockFetch.mock.calls[0];
    const requestBody = JSON.parse(fetchCall[1].body);
    const mustClauses = requestBody.query.bool.must;
    expect(mustClauses.some((c: any) => c.term?.userId === 'u1')).toBe(true);
    expect(mustClauses.some((c: any) => c.term?.eventType === 'USER_CREATED')).toBe(true);
  });

  it('returns 500 when OpenSearch is unreachable', async () => {
    const adminPayload = Buffer.from(JSON.stringify({
      sub: 'admin-123', roles: ['ROLE_ADMIN'],
      exp: Math.floor(Date.now() / 1000) + 3600,
    })).toString('base64url');

    mockFetch.mockRejectedValue(new Error('Connection refused'));

    const event = makeEvent({
      headers: { authorization: `Bearer header.${adminPayload}.sig` },
    });
    const result = await handler(event);
    expect(result.statusCode).toBe(500);
  });
});
