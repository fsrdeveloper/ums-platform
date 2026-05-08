import { SESClient, SendEmailCommand } from '@aws-sdk/client-ses';
import { Logger } from '@aws-lambda-powertools/logger';

export interface EmailParams {
  to: string;
  subject: string;
  body: string;
}

export class EmailService {
  private readonly client: SESClient;
  private readonly fromAddress: string;
  private readonly logger: Logger;

  constructor(client: SESClient, fromAddress: string, logger: Logger) {
    this.client = client;
    this.fromAddress = fromAddress;
    this.logger = logger;
  }

  async sendWelcome(to: string, firstName: string): Promise<void> {
    await this.send({
      to,
      subject: 'Welcome to UMS!',
      body: `Hi ${firstName},\n\nWelcome! Your account has been created successfully.\n\nYou can now log in and start using the platform.\n\nBest,\nThe UMS Team`,
    });
  }

  async sendSuspensionNotice(to: string, firstName: string): Promise<void> {
    await this.send({
      to,
      subject: 'Your UMS account has been suspended',
      body: `Hi ${firstName},\n\nYour account has been suspended. Please contact support if you believe this is a mistake.\n\nBest,\nThe UMS Team`,
    });
  }

  private async send(params: EmailParams): Promise<void> {
    try {
      await this.client.send(
        new SendEmailCommand({
          Source: this.fromAddress,
          Destination: { ToAddresses: [params.to] },
          Message: {
            Subject: { Data: params.subject, Charset: 'UTF-8' },
            Body: {
              Text: { Data: params.body, Charset: 'UTF-8' },
            },
          },
        }),
      );

      this.logger.info('Email sent', { to: params.to, subject: params.subject });
    } catch (error) {
      this.logger.error('Failed to send email', {
        to: params.to,
        subject: params.subject,
        error,
      });
      throw error;
    }
  }
}
