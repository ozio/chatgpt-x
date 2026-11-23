# Sign-in and session lifecycle

Interactive sign-in opens the web login controller on the phone. Session restore
and renewal run through the native session transport. The native UIKit screen
handles the sign-in state and gets a validated session summary from the API
session provider. [Login controller](../ios/auth/CGXWebLoginController.m) · [Session provider](../ios/api/CGXAPISessionProvider.m)

## Storage and ownership

- The app stores a versioned session record in its own Keychain namespace. The
  record is private. Preserve the bundle ID and storage identifiers when renaming
  source symbols. The store also reads the legacy record for migration.
- The session checks the account with the service before accepting a new record.
  A credential's expiry read locally guides scheduling. Account validation
  establishes ownership. Automatic renewal must match the saved owner.
- A successful owner validation can be reused briefly in the current process.
  The cache is bound to the current session generation and uses elapsed and
  wall-clock time to reject stale checks. Renew, sign-in and logout invalidate
  earlier work.

[Session coordinator](../ios/auth/CGXWebSession.m) · [Keychain storage](../ios/auth/CGXWebStore.m) · [Native transport](../ios/auth/CGXWebTransport.m)

## Recover, reauthenticate, or sign out

Restore handles a usable saved credential and a renewable record as separate
paths. A temporary network or service failure can leave the record available for
recovery. An invalid session can require interactive sign-in. On explicit
sign-out the session writes a durable signed-out record, clears the local cookie
jar, and cleans up legacy storage. Late callbacks from the former session are
discarded by generation and request guards.

The app coordinator updates the API context before applying the new session to
history and recovery. Clearing or renaming session storage during a refactor can
strand the existing login. A chat recovery snapshot is separate, scoped to the
account and workspace, and used after session validation. [App coordinator](../ios/chat/CGXChatCoordinator.m) · [Message recovery](streaming.md)

## Regression checks

Use a mocked store, cookie jar, transport and clock to check cold restore,
temporary errors, expiry, owner mismatch, and logout where a late reply arrives
after the session changes. Keep credentials, cookies and account identifiers out
of diagnostics. On the device, update over the existing build and verify that
the current session and unsent draft survive. Use a synthetic store to test logout
and migration without clearing the user's account. [Session test seams](../ios/auth/CGXWebSession.h) · [USB update workflow](device.md)
