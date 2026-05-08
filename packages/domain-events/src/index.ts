/**
 * @ums/domain-events
 *
 * Single source of truth for all domain event types published to Kinesis.
 * Shared across:
 *   - TypeScript Lambda functions (email-notification, audit-query)
 *   - React web frontend
 *   - React Native mobile app
 *
 * Never import event types from individual services — always import from here.
 */

export type EventSource =
  | 'auth-service'
  | 'user-service'
  | 'team-service';

export type EventType =
  | 'USER_REGISTERED'
  | 'USER_LOGGED_IN'
  | 'USER_UPDATED'
  | 'USER_DELETED'
  | 'USER_SUSPENDED'
  | 'MFA_ENABLED'
  | 'ROLE_ASSIGNED'
  | 'ROLE_REVOKED'
  | 'TEAM_CREATED'
  | 'TEAM_UPDATED'
  | 'TEAM_DELETED'
  | 'TEAM_MEMBER_ADDED'
  | 'TEAM_MEMBER_REMOVED';

export interface DomainEvent<T = unknown> {
  eventType: EventType;
  source: EventSource;
  version: string;
  timestamp: string;
  payload: T;
}

// ── Auth Service events ────────────────────────────────────────────────────

export interface UserRegisteredPayload {
  userId: string;   // auth.credentials id
  email: string;
  firstName: string;
  lastName: string;
  timestamp: string;
}

export interface UserLoggedInPayload {
  userId: string;
  email: string;
  timestamp: string;
}

export interface MfaEnabledPayload {
  userId: string;
  timestamp: string;
}

// ── User Service events ────────────────────────────────────────────────────

export interface UserUpdatedPayload {
  userId: string;   // users.user_profiles id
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

export interface RoleRevokedPayload {
  userId: string;
  roleName: string;
  revokedBy: string;
  timestamp: string;
}

// ── Team Service events ───────────────────────────────────────────────────

export interface TeamCreatedPayload {
  teamId: string;
  name: string;
  ownerId: string;
  timestamp: string;
}

export interface TeamMemberAddedPayload {
  teamId: string;
  userId: string;
  role: string;
  addedBy: string;
  timestamp: string;
}

export interface TeamMemberRemovedPayload {
  teamId: string;
  userId: string;
  removedBy: string;
  timestamp: string;
}

// ── Typed event constructors ──────────────────────────────────────────────

export type UserRegisteredEvent   = DomainEvent<UserRegisteredPayload>;
export type UserLoggedInEvent     = DomainEvent<UserLoggedInPayload>;
export type UserUpdatedEvent      = DomainEvent<UserUpdatedPayload>;
export type UserDeletedEvent      = DomainEvent<UserDeletedPayload>;
export type UserSuspendedEvent    = DomainEvent<UserSuspendedPayload>;
export type RoleAssignedEvent     = DomainEvent<RoleAssignedPayload>;
export type TeamCreatedEvent      = DomainEvent<TeamCreatedPayload>;
export type TeamMemberAddedEvent  = DomainEvent<TeamMemberAddedPayload>;
