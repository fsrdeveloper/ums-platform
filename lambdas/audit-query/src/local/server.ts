/**
 * Local HTTP server wrapper for the audit-query Lambda.
 * Exposes the same query logic as an Express API so it can run in Docker.
 * In production this is triggered by API Gateway — here it's a plain HTTP server.
 */
import express from 'express';

const app  = express();
const PORT = process.env['PORT'] ?? '3001';

const OPENSEARCH_ENDPOINT = process.env['OPENSEARCH_ENDPOINT'] ?? 'http://opensearch:9200';
const OPENSEARCH_INDEX    = process.env['OPENSEARCH_INDEX']    ?? 'ums-audit';
const JWT_SECRET          = process.env['JWT_SECRET']          ?? '';

app.use(express.json());

// Health check
app.get('/health', (_req, res) => res.json({ status: 'UP', service: 'audit-query' }));

// Audit query endpoint — mirrors what Lambda exposes via API Gateway
app.get('/v1/audit', async (req, res) => {
  try {
    const authHeader = req.headers['authorization'] ?? '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : null;
    if (!token) return res.status(401).json({ status: 401, title: 'Unauthorized', detail: 'Missing token' });

    const claims = decodeJwt(token);
    if (!claims) return res.status(401).json({ status: 401, title: 'Unauthorized', detail: 'Invalid token' });

    const { userId, eventType, from, to, page = '0', size = '20' } = req.query as Record<string, string>;
    const fromDate = from ?? new Date(Date.now() - 7 * 86400000).toISOString();
    const toDate   = to   ?? new Date().toISOString();
    const pageNum  = parseInt(page, 10);
    const pageSize = Math.min(parseInt(size, 10), 100);

    const must: object[] = [{ range: { eventTimestamp: { gte: fromDate, lte: toDate } } }];
    if (userId)    must.push({ term: { userId } });
    if (eventType) must.push({ term: { eventType } });

    const query = {
      from: pageNum * pageSize,
      size: pageSize,
      sort: [{ eventTimestamp: { order: 'desc' } }],
      query: { bool: { must } },
    };

    const response = await fetch(`${OPENSEARCH_ENDPOINT}/${OPENSEARCH_INDEX}/_search`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(query),
    });

    if (!response.ok) {
      const err = await response.text();
      console.error('OpenSearch error:', err);
      return res.status(502).json({ status: 502, title: 'Bad Gateway', detail: 'OpenSearch query failed' });
    }

    const data = await response.json() as { hits: { total: { value: number }; hits: Array<{ _source: unknown }> } };
    return res.json({
      total: data.hits.total.value,
      page: pageNum,
      size: pageSize,
      items: data.hits.hits.map(h => h._source),
    });
  } catch (err) {
    console.error('Audit query error:', err);
    return res.status(500).json({ status: 500, title: 'Internal Server Error' });
  }
});

function decodeJwt(token: string): Record<string, unknown> | null {
  try {
    const [, payloadB64] = token.split('.');
    if (!payloadB64) return null;
    const payload = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf-8')) as Record<string, unknown>;
    const exp = payload['exp'] as number;
    if (exp && Date.now() / 1000 > exp) return null;
    return payload;
  } catch { return null; }
}

app.listen(PORT, () => console.log(`audit-query listening on :${PORT}`));
