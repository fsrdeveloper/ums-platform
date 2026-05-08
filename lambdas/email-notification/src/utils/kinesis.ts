import type { KinesisStreamRecord } from 'aws-lambda';
import type { DomainEvent } from '../types/events';

/**
 * Decodes and parses a Kinesis stream record into a typed DomainEvent.
 * Kinesis data is base64-encoded JSON.
 *
 * Returns null for records that cannot be parsed (malformed data).
 * Callers should skip null records without retrying — bad shape is unrecoverable.
 */
export function parseKinesisRecord(record: KinesisStreamRecord): DomainEvent | null {
  try {
    const decoded = Buffer.from(record.kinesis.data, 'base64').toString('utf-8');
    const event = JSON.parse(decoded) as DomainEvent;

    if (!event.eventType || !event.source || !event.payload) {
      return null;
    }

    return event;
  } catch {
    return null;
  }
}
