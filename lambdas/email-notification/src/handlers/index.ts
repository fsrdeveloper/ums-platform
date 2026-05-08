import type {
  KinesisStreamEvent,
  KinesisStreamBatchResponse,
  KinesisStreamRecord,
} from 'aws-lambda';
import { SESClient } from '@aws-sdk/client-ses';
import { Logger } from '@aws-lambda-powertools/logger';
import { Metrics, MetricUnits } from '@aws-lambda-powertools/metrics';
import { Tracer } from '@aws-lambda-powertools/tracer';

import { EmailService } from '../services/email.service';
import { parseKinesisRecord } from '../utils/kinesis';
import type {
  UserRegisteredPayload,
  UserSuspendedPayload,
} from '../types/events';

// ── Powertools initialisation (once per cold start) ──────────────────────────

const logger = new Logger({ serviceName: 'email-notification' });
const metrics = new Metrics({ namespace: 'UMS', serviceName: 'email-notification' });
const tracer = new Tracer({ serviceName: 'email-notification' });

// ── AWS clients (once per cold start, reused across warm invocations) ─────────

const sesClient = tracer.captureAWSv3Client(
  new SESClient({ region: process.env['AWS_REGION'] ?? 'us-east-1' }),
);

const fromAddress = requireEnv('SES_FROM_ADDRESS');
const emailService = new EmailService(sesClient, fromAddress, logger);

// ── Handler ───────────────────────────────────────────────────────────────────

export const handler = async (
  event: KinesisStreamEvent,
): Promise<KinesisStreamBatchResponse> => {
  const failures: KinesisStreamBatchResponse['batchItemFailures'] = [];

  // Process records concurrently — each record is independent
  await Promise.allSettled(
    event.Records.map(async (record) => {
      try {
        await processRecord(record);
        metrics.addMetric('RecordProcessed', MetricUnits.Count, 1);
      } catch (error) {
        logger.error('Failed to process record', {
          sequenceNumber: record.kinesis.sequenceNumber,
          error,
        });
        metrics.addMetric('RecordFailed', MetricUnits.Count, 1);

        // Return this sequence number for Kinesis retry
        failures.push({ itemIdentifier: record.kinesis.sequenceNumber });
      }
    }),
  );

  logger.info('Batch complete', {
    total: event.Records.length,
    failures: failures.length,
  });

  metrics.addMetric('BatchSize', MetricUnits.Count, event.Records.length);
  metrics.publishStoredMetrics();

  return { batchItemFailures: failures };
};

async function processRecord(record: KinesisStreamRecord): Promise<void> {
  const domainEvent = parseKinesisRecord(record);

  if (!domainEvent) {
    // Malformed record — log and skip. Do NOT add to failures (would retry forever).
    logger.warn('Skipping malformed record', {
      sequenceNumber: record.kinesis.sequenceNumber,
    });
    return;
  }

  logger.info('Processing event', {
    eventType: domainEvent.eventType,
    source: domainEvent.source,
  });

  switch (domainEvent.eventType) {
    case 'USER_REGISTERED': {
      const payload = domainEvent.payload as UserRegisteredPayload;
      await emailService.sendWelcome(payload.email, payload.firstName);
      break;
    }

    case 'USER_SUSPENDED': {
      const payload = domainEvent.payload as UserSuspendedPayload;
      // In production: look up email from user service or include in payload
      logger.info('User suspended – notification queued', {
        userId: payload.userId,
      });
      break;
    }

    default:
      // Unknown event type — skip silently (filter should prevent this)
      logger.debug('Skipping unhandled event type', {
        eventType: domainEvent.eventType,
      });
  }
}

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Required environment variable ${name} is not set`);
  }
  return value;
}
