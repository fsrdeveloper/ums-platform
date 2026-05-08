import type { KinesisStreamEvent } from 'aws-lambda';
import { handler } from '../src/handlers/index';
import { EmailService } from '../src/services/email.service';

// Mock AWS Lambda Powertools
jest.mock('@aws-lambda-powertools/logger');
jest.mock('@aws-lambda-powertools/metrics');
jest.mock('@aws-lambda-powertools/tracer');

// Mock EmailService
jest.mock('../src/services/email.service');

const MockEmailService = EmailService as jest.MockedClass<typeof EmailService>;

// ── Helpers ───────────────────────────────────────────────────────────────────

function makeRecord(eventType: string, payload: unknown, seq = 'seq-001') {
  const event = {
    eventType,
    source: 'user-service',
    version: '1.0',
    timestamp: new Date().toISOString(),
    payload,
  };
  return {
    kinesis: {
      sequenceNumber: seq,
      data: Buffer.from(JSON.stringify(event)).toString('base64'),
      approximateArrivalTimestamp: Date.now() / 1000,
      partitionKey: 'test',
      kinesisSchemaVersion: '1.0',
    },
    eventSource: 'aws:kinesis',
    eventSourceARN: 'arn:aws:kinesis:us-east-1:123:stream/test',
    eventID: `shardId-000:${seq}`,
    eventVersion: '1.0',
    invokeIdentityArn: 'arn:aws:iam::123:role/lambda',
    awsRegion: 'us-east-1',
  };
}

function makeEvent(...records: ReturnType<typeof makeRecord>[]): KinesisStreamEvent {
  return { Records: records };
}

// ── Tests ─────────────────────────────────────────────────────────────────────

describe('email-notification handler', () => {
  let sendWelcomeMock: jest.Mock;

  beforeEach(() => {
    jest.clearAllMocks();
    process.env['SES_FROM_ADDRESS'] = 'no-reply@ums.company.com';
    sendWelcomeMock = jest.fn().mockResolvedValue(undefined);
    MockEmailService.prototype.sendWelcome = sendWelcomeMock;
  });

  it('sends welcome email for USER_REGISTERED event', async () => {
    const event = makeEvent(
      makeRecord('USER_REGISTERED', {
        userId: 'user-123',
        email: 'alice@example.com',
        firstName: 'Alice',
        lastName: 'Smith',
        timestamp: new Date().toISOString(),
      }),
    );

    const result = await handler(event);

    expect(result.batchItemFailures).toHaveLength(0);
    expect(sendWelcomeMock).toHaveBeenCalledWith('alice@example.com', 'Alice');
  });

  it('returns no failures for unknown event types', async () => {
    const event = makeEvent(makeRecord('TEAM_CREATED', { teamId: 't-1' }));

    const result = await handler(event);

    expect(result.batchItemFailures).toHaveLength(0);
    expect(sendWelcomeMock).not.toHaveBeenCalled();
  });

  it('returns failure for record that throws during email send', async () => {
    sendWelcomeMock.mockRejectedValue(new Error('SES throttled'));

    const event = makeEvent(
      makeRecord('USER_REGISTERED', {
        userId: 'user-456',
        email: 'bob@example.com',
        firstName: 'Bob',
        lastName: 'Jones',
        timestamp: new Date().toISOString(),
      }, 'seq-fail'),
    );

    const result = await handler(event);

    expect(result.batchItemFailures).toHaveLength(1);
    expect(result.batchItemFailures[0]?.itemIdentifier).toBe('seq-fail');
  });

  it('skips malformed records without adding to failures', async () => {
    const badRecord = {
      kinesis: {
        sequenceNumber: 'seq-bad',
        data: '!!!not-base64!!!',
        approximateArrivalTimestamp: Date.now() / 1000,
        partitionKey: 'test',
        kinesisSchemaVersion: '1.0',
      },
      eventSource: 'aws:kinesis',
      eventSourceARN: 'arn:aws:kinesis:us-east-1:123:stream/test',
      eventID: 'shardId-000:seq-bad',
      eventVersion: '1.0',
      invokeIdentityArn: 'arn:aws:iam::123:role/lambda',
      awsRegion: 'us-east-1',
    };

    const result = await handler(makeEvent(badRecord as never));

    expect(result.batchItemFailures).toHaveLength(0);
    expect(sendWelcomeMock).not.toHaveBeenCalled();
  });

  it('processes a mixed batch concurrently', async () => {
    const event = makeEvent(
      makeRecord('USER_REGISTERED', { userId: 'u1', email: 'u1@example.com', firstName: 'U1', lastName: 'L', timestamp: '' }, 'seq-1'),
      makeRecord('USER_REGISTERED', { userId: 'u2', email: 'u2@example.com', firstName: 'U2', lastName: 'L', timestamp: '' }, 'seq-2'),
      makeRecord('TEAM_CREATED', { teamId: 't-1' }, 'seq-3'),
    );

    const result = await handler(event);

    expect(result.batchItemFailures).toHaveLength(0);
    expect(sendWelcomeMock).toHaveBeenCalledTimes(2);
  });
});
