# Architecture and operation contracts

ChatGPT X is an Objective-C UIKit app for armv7 and iOS 6. The app uses the UI
kit for its screens and operation contracts to connect them to local work and
network providers. [Development guide](development.md) · [UI kit](ui-kit.md)

## From a screen to a provider

1. A controller calls `CGXAPICore` on the main thread with an operation ID
   and parameters. The core takes a bounded snapshot and checks it against the
   request schema.
2. The coordinator composes the registry and provider chain. Provider ownership
   and order matter because several feature families extend the same registry.
   Admission manifests and runtime state decide whether an operation can run.
   A schema describes the operation's shape. The feature map records its
   implementation status.
3. Providers deliver events and completion on the main thread. The core validates
   events and results, completes an invocation once, and discards events from a
   stale context. The session adapter supplies an opaque account and workspace key.
   A context change cancels outstanding requests and invalidates old callbacks.

[Core and provider interface](../ios/api/CGXAPICore.h) · [Coordinator](../ios/chat/CGXChatCoordinator.m) · [Feature matrix](feature-matrix.md)

## Where the contracts live

The base registry is [native-api/contracts.json](../contracts/native-api/contracts.json).
The build script captures feature registries under `contracts` and packages
them with the matching provider and admission rules.
[Conversation catalog contracts](../contracts/conversation-catalog/contracts.json) · [Project conversation contracts](../contracts/projects/conversation-contracts.json) · [Remote library contracts](../contracts/library/remote-file-contracts.json) · [Codex contracts](../contracts/codex/contracts.json) · [Package build](../scripts/build-chat.py)

The admission manifests record which operations each composition admits.
Keep the operation ID and schema, provider routing, and availability checks
in sync when changing an operation.
[Conversation service admission](../contracts/conversation-services/admission.json) · [Account feature admission](../contracts/account-features/admission.json)

Journaled mutations reserve the operation ID before dispatch. A rejection before
dispatch can support an explicit retry where the operation permits it. An
ambiguous result retains its original operation ID and follows the operation's
recovery path. The journal prevents duplicate local dispatch. Server persistence
needs its own confirmation. [Operation journal](../ios/api/CGXAPIOperations.m) · [Message recovery](streaming.md)

## Regression checks

- Compare the operation IDs, schemas, owning providers, and admission grants before
  and after moving a module. Include the fallback path when a registry extension
  is missing or invalid.
- Use synthetic responses to exercise malformed requests, unsupported capabilities,
  cancellation, stale context, and uncertain mutation results.
- Use canonical response header names in HTTP fixtures, such as `Content-Type`.
  Read them with the case-insensitive `CGXAPIHTTPHeaderValue` helper.
  [HTTP interface](../ios/api/CGXAPIHTTP.h)
- Verify resources in the ordinary IPA and test-only code in the acceptance IPA.
  Open the affected screen on the iPhone after an app change.
  [Build guide](building.md) · [Device guide](device.md)
