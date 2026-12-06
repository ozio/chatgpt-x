# Attachments, previews, and local files

The media path has separate owners for acquisition, local storage, upload
state, and display. Keep these boundaries when moving code out of the
numbered modules.

| Responsibility | Source |
| --- | --- |
| Open the picker or Inbox and pass a selected file to the app | [Attachment picker](../ios/screens/attachments/CGXAttachmentPicker.m) · [Inbox screen](../ios/screens/attachments/CGXInboxController.m) |
| Import and verify a file, maintain the asset index, and recover local state | [File store](../ios/core/CGXFiles.m) |
| Bind assets to an account context and draft, dispatch upload, and track processing | [Media provider](../ios/api/attachments/CGXAttachmentProvider.m) |
| Request previews, cache displayed images, and show a placeholder when needed | [Image preview](../ios/screens/images/CGXImagePreview.m) |
| Present the attachment and send it with the correct draft | [Conversation controller](../ios/chat/CGXChatConversationController.m) |

## Keep local and remote state distinct

Use asset descriptors and the file store's verified reader when reopening a
local asset. Keep preview data and exportable original data distinct. An
imported file, confirmed upload bytes, and a ready attachment describe
different stages. The media provider has a separate processing-resume path for
eligible records with confirmed bytes. Write transitions belong to the same
account, context generation and draft as the initial request.
[File store interface](../ios/core/CGXFiles.h) · [Media interface](../ios/api/attachments/CGXAttachmentProvider.h)

## Regression checks

- Use generated images and audio in a disposable file store. Check import,
  verified reread, reopening, and removal. Include rejected oversized files and
  a changed descriptor. Limits belong to the current store and provider policy.
- Simulate an interrupted upload and a confirmed upload with pending processing.
  Check that ambiguous upload results stay explicit and a processing check does
  not resend the file. Test cancel and a late result after changing context.
- Apply the acceptance fixture for media UI, then check import into a draft,
  thumbnail, full preview and fallback on the phone. Follow the device guide
  for the final ordinary build.
  [Media fixture](../tests/chat-models-device/PhoneFixture.m) · [Device guide](device.md)
