/**
 * Shared domain event types published by UMS services to Kinesis.
 * This file can be extracted into a @ums/domain-events npm package
 * and shared across Lambdas, the Angular frontend, and any BFF layer.
 */

export type EventSource = 'auth-service' | 'user-service' | 'team-service';

export interface DomainEvent<T = unknown> {
  eventType: EventType;
  source: EventSource;
  version: string;
  timestamp: string;
  payload: T;
}

export type EventType =
  | 'USER_REGISTERED'
  | 'USER_LOGGED_IN'
  | 'USER_UPDATED'
  | 'USER_DELETED'
  | 'USER_SUSPENDED'
  | 'MFA_ENABLED'
  | 'ROLE_ASSIGNED'
  | 'TEAM_CREATED'
  | 'TEAM_MEMBER_ADDED'
  | 'TEAM_MEMBER_REMOVED';

export interface UserRegisteredPayload {
  userId: string;
  email: string;
  firstName: string;
  lastName: string;
  timestamp: string;
}

export interface UserUpdatedPayload {
  userId: string;
  updatedBy: string;
  timestamp: string;
}

export interface UserDeletedPayload {
  userId: string;
  deletedBy: string;
  timestamp: string;
}

export interface UserSuspendedPayload {
  userId: string;
  suspendedBy: string;
  timestamp: string;
}

export interface RoleAssignedPayload {
  userId: string;
  roleName: string;
  assignedBy: string;
  timestamp: string;
}

export interface UserLoggedInPayload {
  userId: string;
  email: string;
  timestamp: string;
}
