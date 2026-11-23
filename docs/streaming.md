# Message streaming and recovery

During a regular Send, streamed text, the terminal signal and persistence
in history are three distinct observations. An interrupted
stream may have already produced part or all of the answer. Recovery checks
the existing result by reading history under the original operation and context.
[Native message provider](../ios/chat/CGXChatNativeProvider.m)

## Send and readback

The native provider uses the preparation interface for a new attempt and the
native HTTP and wire layers for the response. The wire decoder maps stream
events into bounded data for Core and the conversation controller. Changes to
parsing should preserve split events, intermediate message state, and terminal
errors. [Preparation](web-runtime.md) · [Native HTTP](../ios/chat/CGXChatNativeHTTP.m) · [Wire decoder](../ios/api/CGXAPIWire.m)

When an eligible normal text stream fails after showing text, the provider can
check history. The recovery policy matches the conversation and message IDs and
the original user-text hash. An in-progress answer must extend the visible
partial text. A finished, identity-matched history answer is canonical, including
when its Markdown differs from the streamed text. Unconfirmed results keep the
partial text and uncertain state. Readback is serialized and bounded by attempt
count and deadline. [Readback policy](../ios/chat/CGXChatNativePolicy.m) · [Provider](../ios/chat/CGXChatNativeProvider.m)

## Foreground and cold launch

Private snapshots store the current exchange alongside the operation journal.
The app binds snapshots to the account and workspace. After session restore,
the conversation controller can offer one eligible snapshot and use
`messages.reconcile` for a read-only check. The visible Check action uses the
same operation. A new draft takes precedence over restoring an old exchange.
Temporary chats have no history readback. Stop and context changes invalidate
pending recovery. [Snapshot store](../ios/chat/CGXChatRecoveryStore.m) · [Conversation controller](../ios/chat/CGXChatConversationController.m)

## Regression checks

- Feed synthetic fragmented SSE and a disconnect after partial text, then supply
  matching history. Expect one generation dispatch, a retained partial answer,
  and completion after the matching history read.
- Repeat with a mismatched message, delayed history and a context change. Check
  that the UI retains the original partial text where appropriate and never
  dispatches a replacement generation during reconciliation.
- On the phone, verify background return and cold launch with an existing draft
  and a controlled fixture. If a live check is required, follow the small,
  sequential request budget in the [project instructions](../AGENTS.md).

The earlier iPhone experiment confirmed one injected stream interruption followed
by a successful readback. It supplies a regression scenario. Use the current
verification workflow for timing comparisons. [Development guide](development.md#6-checking-your-work)
