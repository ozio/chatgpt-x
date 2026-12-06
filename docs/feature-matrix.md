# Feature matrix

This matrix compares the capabilities of **ChatGPT iOS 1.2026.328** with the
public OpenAI API, Codex SDK and ChatGPT X for iOS 6. The iOS column draws on
public mobile documentation and the [reference app audit](feature-map.md).

## How to read the matrix

The **API** column covers the public OpenAI developer API, including Responses,
Realtime and Agents. **Codex SDK** covers the public TypeScript and Python libraries.
**ChatGPT X** and **Official iOS App** report support in the two applications.

| Icon | Status | Meaning |
|---|---|---|
| ✅ | Supported | The capability is available on this surface. In both app columns, this includes flows that open in a browser. |
| 🟡 | Partial | Part of the workflow is available, or the caller can use related primitives. |
| ❌ | Unavailable | The feature is unavailable on this surface. |
| ⬜ | Open | A candidate for ChatGPT X, subject to service access and verification. |
| ⛔ | iOS 6 limit | The native workflow requires newer platform capabilities. |
| 🔧 | Client API only | ChatGPT X has an internal request layer for the feature. The user flow remains open. |
| ⚪ | Hidden | ChatGPT X has code for the feature without an exposed entry point. |
| — | Not applicable | The feature belongs to the application interface or operating system. |
| 🔌 | App Server only | The operation is documented for the separate Codex App Server interface. |

Developer projects and Codex runtimes have their own data. ChatGPT feature
availability can vary by plan, workspace, region and device.

## Sections

- [Chats, history and messaging](#chats-history-and-messaging)
- [Message input](#message-input)
- [Models, Work and tools](#models-work-and-tools)
- [Search and places](#search-and-places)
- [Tasks and schedules](#tasks-and-schedules)
- [Projects](#projects)
- [Library and Spaces](#library-and-spaces)
- [Voice conversations](#voice-conversations)
- [Dictation and read aloud](#dictation-and-read-aloud)
- [Files, camera and documents](#files-camera-and-documents)
- [Images and creativity](#images-and-creativity)
- [System integrations](#system-integrations)
- [Accessibility](#accessibility)
- [Sign-in, sessions and security](#sign-in-sessions-and-security)
- [Workspaces](#workspaces)
- [Subscriptions and limits](#subscriptions-and-limits)
- [Getting started](#getting-started)
- [Settings and personalization](#settings-and-personalization)
- [Memory](#memory)
- [Privacy and data controls](#privacy-and-data-controls)
- [Family, age and support](#family-age-and-support)
- [Shopping, business and ads](#shopping-business-and-ads)
- [dot](#dot)
- [Codex and remote work](#codex-and-remote-work)
- [Health](#health)
- [Finances](#finances)

## Chats, history and messaging

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| New chat <!-- chat.new --> | ✅ | 🟡 | ✅ | ✅ |
| Chat history <!-- chat.history --> | 🟡 | 🟡 | ✅ | ✅ |
| Rename a conversation <!-- chat.rename --> | 🟡 | 🟡 | ✅ | ✅ |
| Archive a chat <!-- chat.archive --> | 🟡 | 🟡 | ✅ | ✅ |
| Restore from archive <!-- chat.unarchive --> | 🟡 | 🟡 | ✅ | ✅ |
| Delete a chat <!-- chat.delete --> | 🟡 | ❌ | ✅ | ✅ |
| Pin conversations <!-- chat.pin --> | 🟡 | ❌ | ✅ | ✅ |
| Temporary chat <!-- chat.temporary --> | ✅ | 🟡 | ✅ | ✅ |
| Branch a conversation <!-- chat.branch --> | 🟡 | 🟡 | ✅ | ✅ |
| Edit a sent message <!-- chat.edit_message --> | 🟡 | ❌ | ✅ | ✅ |
| Retry a failed request <!-- chat.retry --> | ✅ | 🟡 | ✅ | ✅ |
| Copy a response <!-- chat.copy_text --> | — | — | ✅ | ✅ |
| Select part of a response <!-- chat.select_text --> | — | — | ✅ | ✅ |
| Copy Markdown <!-- chat.copy_markdown --> | — | — | ✅ | ✅ |
| Copy a code block <!-- chat.copy_code --> | — | — | ✅ | ✅ |
| Rate a response <!-- chat.feedback --> | ❌ | ❌ | 🔧 | ✅ |
| Live response streaming <!-- chat.stream --> | ✅ | ✅ | ✅ | ✅ |
| Stop generating <!-- chat.stop --> | 🟡 | 🟡 | ✅ | ✅ |
| Continue an unfinished response <!-- chat.continue --> | 🟡 | 🟡 | ✅ | ✅ |
| Formatted response text <!-- chat.rich_text --> | 🟡 | 🟡 | 🟡 | ✅ |
| Response sources and citations <!-- chat.sources --> | ✅ | ❌ | ✅ | ✅ |
| Share a conversation link <!-- chat.share_link --> | ❌ | ❌ | ✅ | ✅ |
| View a shared conversation <!-- chat.shared_view --> | ❌ | ❌ | ✅ | ✅ |
| Delete a shared link <!-- chat.shared_link_delete --> | ❌ | ❌ | ✅ | ✅ |
| Direct messages <!-- chat.dm_inbox --> | ❌ | ❌ | 🔧 | ✅ |
| Message requests <!-- chat.dm_requests --> | ❌ | ❌ | 🔧 | ✅ |
| Message delivery status <!-- chat.dm_delivery --> | ❌ | ❌ | 🔧 | ✅ |
| ChatGPT in conversations <!-- chat.dm_ask_chatgpt --> | 🟡 | ❌ | 🔧 | ✅ |
| Message reply threads <!-- chat.dm_threads --> | ❌ | ❌ | 🔧 | ✅ |
| Block a contact <!-- chat.dm_block --> | ❌ | ❌ | 🔧 | ✅ |
| Chat profile <!-- chat.profile --> | ❌ | ❌ | 🔧 | ✅ |
| Regenerate a response <!-- chat.regenerate --> | 🟡 | 🟡 | ✅ | ✅ |
| React to a message <!-- chat.message_reaction --> | ❌ | ❌ | 🔧 | ✅ |
| Report a conversation <!-- chat.report --> | ❌ | ❌ | ✅ | ✅ |
| Reply to a message <!-- chat.dm_reply --> | ❌ | ❌ | 🔧 | ✅ |
| Delete a message <!-- chat.dm_delete_message --> | ❌ | ❌ | 🔧 | ✅ |
| Lock a conversation <!-- chat.lock --> | ❌ | ❌ | ✅ | ✅ |
| Open locked conversations <!-- chat.locked_list --> | ❌ | ❌ | ✅ | ✅ |
| Unlock a conversation <!-- chat.unlock --> | ❌ | ❌ | ✅ | ✅ |
| Locked chats and memory <!-- chat.locked_memory --> | ❌ | ❌ | ✅ | ✅ |

[Conversations API][api-conversations] · [Responses API][api-responses] · [API data controls][api-data] · [Codex SDK][sdk-guide]

## Message input

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Conversation starters <!-- compose.suggestions --> | 🟡 | ❌ | ⚪ | ✅ |
| Input autocomplete <!-- compose.autocomplete --> | 🟡 | ❌ | ⚪ | ✅ |
| Full-screen prompt editor <!-- compose.fullscreen --> | — | — | ✅ | ✅ |
| Mention apps and sources <!-- compose.mentions --> | 🟡 | 🟡 | ⚪ | ✅ |
| Next prompt prediction in Work <!-- compose.work_prediction --> | 🟡 | ❌ | ⚪ | ✅ |
| Send a text message <!-- compose.send --> | ✅ | 🟡 | ✅ | ✅ |
| Answer clarifying questions <!-- compose.clarifications --> | 🟡 | ❌ | ✅ | ✅ |

[Responses API][api-responses] · [Codex SDK input types][sdk-python]

## Models, Work and tools

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Choose a model and mode <!-- tools.model_picker --> | ✅ | 🟡 | ✅ | ✅ |
| Reasoning effort <!-- tools.reasoning_effort --> | ✅ | 🟡 | ✅ | ✅ |
| Model progress <!-- tools.reasoning_status --> | 🟡 | 🟡 | ✅ | ✅ |
| Deep research <!-- tools.deep_research --> | ✅ | ❌ | ✅ | ✅ |
| Download research results <!-- tools.research_export --> | 🟡 | ❌ | ✅ | ✅ |
| Data analysis and calculations <!-- tools.data_analysis --> | ✅ | 🟡 | 🟡 | ✅ |
| Sandboxed code execution <!-- tools.code_execution --> | ✅ | 🟡 | 🔧 | ✅ |
| Study mode <!-- tools.study --> | 🟡 | ❌ | ✅ | ✅ |
| Review flashcards <!-- tools.flashcards_study --> | 🟡 | ❌ | 🔧 | ✅ |
| Edit flashcards <!-- tools.flashcards_edit --> | 🟡 | ❌ | 🔧 | ✅ |
| Browse the whole deck <!-- tools.flashcards_grid --> | 🟡 | ❌ | 🔧 | ✅ |
| Shared quizzes <!-- tools.shared_quiz --> | 🟡 | ❌ | ⬜ | ✅ |
| Apps and plugins catalog <!-- tools.apps_catalog --> | 🟡 | 🔌 | ✅ | ✅ |
| Install and enable an app <!-- tools.app_install --> | 🟡 | 🔌 | ✅ | ✅ |
| Remove a connected app <!-- tools.app_remove --> | 🟡 | 🔌 | ✅ | ✅ |
| Sign in to a connected service <!-- tools.connector_auth --> | 🟡 | 🔌 | 🔧 | ✅ |
| Reconnect a service <!-- tools.connector_reconnect --> | 🟡 | 🔌 | 🔧 | ✅ |
| Disconnect a service account <!-- tools.connector_disconnect --> | 🟡 | ❌ | ✅ | ✅ |
| Sync settings and status <!-- tools.connector_settings --> | 🟡 | ❌ | ✅ | ✅ |
| Approve external actions <!-- tools.action_approval --> | ✅ | ❌ | ✅ | ✅ |
| Skills catalog <!-- tools.skills --> | 🟡 | 🟡 | ⚪ | ✅ |
| Interactive app blocks <!-- tools.app_blocks --> | 🟡 | 🟡 | 🔧 | ✅ |
| View the cloud browser <!-- tools.cloud_browser_live --> | 🟡 | ❌ | ⬜ | ✅ |
| Control the cloud browser <!-- tools.cloud_browser_takeover --> | 🟡 | ❌ | ⬜ | ✅ |
| Site sign-in for tasks <!-- tools.browser_login --> | ✅ | ❌ | ⬜ | ✅ |
| Work mode <!-- tools.work_mode --> | 🟡 | 🟡 | ✅ | ✅ |
| Continue a response in Work <!-- tools.work_handoff --> | 🟡 | 🟡 | ✅ | ✅ |
| Text editor for responses <!-- tools.writing_editor --> | 🟡 | ❌ | 🔧 | ✅ |
| Email draft in a response <!-- tools.email_draft --> | 🟡 | ❌ | ✅ | ✅ |
| Send a prepared email <!-- tools.email_send --> | 🟡 | ❌ | 🔧 | ✅ |
| College application plan <!-- tools.college_plan --> | 🟡 | ❌ | 🔧 | ✅ |
| List of schools <!-- tools.college_schools --> | 🟡 | ❌ | 🔧 | ✅ |
| Application tasks <!-- tools.college_tasks --> | 🟡 | ❌ | 🔧 | ✅ |
| Application timeline <!-- tools.college_timeline --> | 🟡 | ❌ | 🔧 | ✅ |
| Regular plan updates <!-- tools.college_updates --> | 🟡 | ❌ | 🔧 | ✅ |
| Model version <!-- tools.model_version --> | ✅ | 🟡 | ✅ | ✅ |
| Automatic deeper reasoning <!-- tools.model_auto_switch --> | 🟡 | ❌ | ✅ | ✅ |
| Delete a college plan <!-- tools.college_delete --> | 🟡 | ❌ | 🔧 | ✅ |
| Text translation <!-- tools.translate --> | ✅ | ❌ | ✅ | ✅ |
| Translation languages <!-- tools.translate_language --> | ✅ | ❌ | ✅ | ✅ |
| Copy and share a translation <!-- tools.translate_share --> | — | — | ✅ | ✅ |
| Rate a translation <!-- tools.translate_feedback --> | ❌ | ❌ | 🔧 | ✅ |
| Language learning block <!-- tools.language_block --> | 🟡 | ❌ | 🔧 | ✅ |
| Add a phrase to flashcards <!-- tools.language_flashcards --> | 🟡 | ❌ | 🔧 | ✅ |

[Models][api-models] · [API tools][api-tools] · [Deep research model][api-research] · [Code Interpreter][api-code] · [Hosted browser API][api-browser] · [Cloud browser on mobile][ios-cloud-browser] · [MCP][api-mcp] · [Codex App Server][sdk-appserver] · [ChatGPT Work][ios-work]

## Search and places

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Search chat history <!-- search.history --> | 🟡 | ❌ | ✅ | ✅ |
| Global content search <!-- search.global --> | 🟡 | ❌ | ✅ | ✅ |
| Web search <!-- search.web --> | ✅ | 🟡 | ✅ | ✅ |
| Place cards and bookings <!-- search.places --> | 🟡 | ❌ | 🔧 | ✅ |
| Explore feed <!-- search.explore_feed --> | ❌ | ❌ | ⬜ | ✅ |
| Map of found places <!-- search.places_map --> | 🟡 | ❌ | 🔧 | ✅ |
| Follow-up about a place <!-- search.places_followup --> | 🟡 | ❌ | 🔧 | ✅ |

[API tools][api-tools] · [Web search][api-web] · [File search][api-filesearch]

## Tasks and schedules

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Scheduled tasks list <!-- tasks.list --> | 🟡 | ❌ | ✅ | ✅ |
| Create a task <!-- tasks.create --> | 🟡 | ❌ | ✅ | ✅ |
| Edit a task <!-- tasks.edit --> | 🟡 | ❌ | ✅ | ✅ |
| Set a schedule <!-- tasks.schedule --> | 🟡 | ❌ | ✅ | ✅ |
| Pause and resume <!-- tasks.pause_resume --> | 🟡 | ❌ | ✅ | ✅ |
| Run a task now <!-- tasks.run_now --> | 🟡 | ❌ | ✅ | ✅ |
| Delete a task <!-- tasks.delete --> | 🟡 | ❌ | ✅ | ✅ |
| Completion notification <!-- tasks.notify --> | 🟡 | ❌ | 🔧 | ✅ |
| Event-triggered task <!-- tasks.webhook --> | 🟡 | ❌ | ⬜ | ✅ |
| Goals and routines <!-- tasks.goals --> | 🟡 | ❌ | 🔧 | ✅ |
| Routines on the home screen <!-- tasks.routines --> | 🟡 | ❌ | 🔧 | ✅ |
| Task plan and steps <!-- tasks.plan --> | 🟡 | ❌ | 🔧 | ✅ |
| Share tasks by link <!-- tasks.share_import --> | ❌ | ❌ | 🔧 | ✅ |

[Agents API automations][api-automations] · [API webhooks][api-webhooks] · [ChatGPT scheduled tasks][ios-tasks] · [Sharing scheduled tasks][ios-shared-tasks]

## Projects

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Projects list and search <!-- projects.list --> | 🟡 | ❌ | ✅ | ✅ |
| Create a project <!-- projects.create --> | 🟡 | ❌ | ✅ | ✅ |
| Project name and appearance <!-- projects.edit --> | 🟡 | ❌ | ✅ | ✅ |
| Delete a project <!-- projects.delete --> | 🟡 | ❌ | ✅ | ✅ |
| Project instructions <!-- projects.instructions --> | 🟡 | ❌ | ✅ | ✅ |
| New chat in a project <!-- projects.chat --> | 🟡 | ❌ | ✅ | ✅ |
| Move a chat to a project <!-- projects.move_chat --> | 🟡 | ❌ | 🟡 | ✅ |
| Project memory <!-- projects.memory --> | 🟡 | ❌ | 🟡 | ✅ |
| Project sources <!-- projects.files --> | 🟡 | ❌ | 🟡 | ✅ |
| Linked project sources <!-- projects.source_links --> | 🟡 | ❌ | 🔧 | ✅ |
| Create a text source <!-- projects.text_source --> | 🟡 | ❌ | 🔧 | ✅ |
| Share a project <!-- projects.share --> | 🟡 | ❌ | 🔧 | ✅ |
| Sharing source warnings <!-- projects.share_warnings --> | ❌ | ❌ | 🔧 | ✅ |
| Join a shared project <!-- projects.join --> | ❌ | ❌ | 🔧 | ✅ |
| Leave a shared project <!-- projects.leave --> | ❌ | ❌ | 🔧 | ✅ |

[API projects][api-projects] · [API tools][api-tools] · [ChatGPT projects][ios-projects]

## Library and Spaces

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Browse Library files <!-- library.browse --> | 🟡 | ❌ | ✅ | ✅ |
| Search the library <!-- library.search --> | 🟡 | ❌ | ✅ | ✅ |
| Add materials to a prompt <!-- library.attach --> | ✅ | ❌ | 🟡 | ✅ |
| Create folders <!-- library.folders --> | ❌ | ❌ | ✅ | ✅ |
| Move materials <!-- library.move --> | ❌ | ❌ | ✅ | ✅ |
| Rename files and folders <!-- library.rename --> | ❌ | ❌ | ✅ | ✅ |
| Library trash <!-- library.delete --> | ❌ | ❌ | ✅ | ✅ |
| Restore from trash <!-- library.restore --> | ❌ | ❌ | ✅ | ✅ |
| Delete permanently and empty trash <!-- library.delete_forever --> | 🟡 | ❌ | ✅ | ✅ |
| Create and edit a note <!-- library.note --> | ❌ | ❌ | 🔧 | ✅ |
| Version history <!-- library.versions --> | ❌ | ❌ | 🔧 | ✅ |
| Files in a conversation <!-- library.conversation_files --> | ✅ | ❌ | ✅ | ✅ |
| Save items to favorites <!-- library.favorite --> | ❌ | ❌ | 🟡 | ✅ |
| Favorites folders <!-- library.favorite_folders --> | ❌ | ❌ | ✅ | ✅ |
| Share library materials <!-- library.share --> | ❌ | ❌ | 🔧 | ✅ |
| Automatic Library search <!-- library.auto_context --> | ✅ | ❌ | ✅ | ✅ |
| Connected storage files <!-- library.mounted_sources --> | 🟡 | ❌ | ✅ | ✅ |
| Spaces and pages <!-- library.spaces_browse --> | ❌ | ❌ | ⬜ | ✅ |
| Edit a page <!-- library.spaces_edit --> | ❌ | ❌ | ⬜ | ✅ |
| Discuss a page or slides <!-- library.spaces_chat --> | 🟡 | ❌ | ⬜ | ✅ |
| Page roles and inherited access <!-- library.spaces_sharing --> | ❌ | ❌ | 🔧 | ✅ |
| Request page access <!-- library.spaces_request_access --> | ❌ | ❌ | 🔧 | ✅ |
| Spaces activity and mentions <!-- library.spaces_activity --> | ❌ | ❌ | 🔧 | ✅ |

[Files API][api-files] · [File inputs][api-fileinputs] · [File search][api-filesearch] · [Library in ChatGPT][ios-library] · [Library attachment code][x-library]

## Voice conversations

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Voice conversation <!-- voice.conversation --> | ✅ | ❌ | ✅ | ✅ |
| Interrupt a voice response <!-- voice.interrupt --> | ✅ | ❌ | ✅ | ✅ |
| Microphone and sound controls <!-- voice.mute --> | 🟡 | ❌ | ✅ | ✅ |
| End a call <!-- voice.end --> | ✅ | ❌ | ✅ | ✅ |
| Resume a voice conversation <!-- voice.resume --> | 🟡 | ❌ | ✅ | ✅ |
| Choose a voice <!-- voice.choose_voice --> | ✅ | ❌ | ✅ | ✅ |
| Choose a voice mode or model <!-- voice.choose_model --> | ✅ | ❌ | ✅ | ✅ |
| Voice conversation language <!-- voice.language --> | 🟡 | ❌ | ✅ | ✅ |
| Voice conversation transcript <!-- voice.transcript --> | ✅ | ❌ | ✅ | ✅ |
| Voice with the screen locked <!-- voice.background --> | 🟡 | ❌ | ⬜ | ✅ |
| Start Voice automatically <!-- voice.start_on_open --> | 🟡 | ❌ | 🔧 | ✅ |
| Raise phone to ear <!-- voice.raise_to_ear --> | 🟡 | ❌ | ⬜ | ✅ |
| Camera video during Voice <!-- voice.live_camera --> | 🟡 | ❌ | ⬜ | ✅ |
| Screen sharing in Voice <!-- voice.screen_sharing --> | 🟡 | ❌ | ⛔ | ✅ |
| Rate a voice call <!-- voice.call_feedback --> | ❌ | ❌ | 🔧 | ✅ |
| Voice limits and basic model <!-- voice.usage_limits --> | 🟡 | ❌ | ✅ | ✅ |
| Voice connection states <!-- voice.connection_recovery --> | 🟡 | ❌ | ✅ | ✅ |

[Realtime API][api-realtime] · [ChatGPT Voice][ios-voice] · [ReplayKit][apple-replaykit]

## Dictation and read aloud

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Dictate a message <!-- audio.dictation --> | ✅ | ❌ | ✅ | ✅ |
| Stop or cancel dictation <!-- audio.dictation_cancel --> | 🟡 | ❌ | ✅ | ✅ |
| Live dictation text <!-- audio.dictation_streaming --> | ✅ | ❌ | 🟡 | ✅ |
| Transcription failure and retry <!-- audio.dictation_retry --> | 🟡 | ❌ | ✅ | ✅ |
| Dictation history <!-- audio.dictation_history --> | — | — | ⬜ | ✅ |
| Dictation dictionary <!-- audio.dictation_dictionary --> | 🟡 | ❌ | 🔧 | ✅ |
| On-device transcription <!-- audio.local_transcription --> | — | — | 🔧 | ✅ |
| Read a response aloud <!-- audio.read_aloud --> | ✅ | ❌ | ✅ | ✅ |
| Playback controls <!-- audio.playback_controls --> | — | — | ✅ | ✅ |
| Pronunciation and learning audio <!-- audio.pronunciation --> | 🟡 | ❌ | 🔧 | ✅ |

[Transcription][api-transcription] · [Text-to-speech formats][api-speech]

## Files, camera and documents

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Take a photo for a message <!-- media.camera_photo --> | 🟡 | 🟡 | ✅ | ✅ |
| Photos from the library <!-- media.photo_picker --> | 🟡 | 🟡 | ✅ | ✅ |
| Recent photo by the input field <!-- media.recent_photo --> | 🟡 | 🟡 | 🔧 | ✅ |
| Annotate a photo <!-- media.annotate_photo --> | 🟡 | ❌ | 🔧 | ✅ |
| Record video <!-- media.capture_video --> | — | — | 🔧 | ✅ |
| Preview and save video <!-- media.preview_video --> | — | — | 🔧 | ✅ |
| Audio attachment from a recording <!-- media.record_audio_attachment --> | 🟡 | ❌ | 🔧 | ✅ |
| Play an audio attachment <!-- media.audio_attachment_playback --> | — | — | 🔧 | ✅ |
| Upload files <!-- media.file_upload --> | ✅ | 🟡 | ✅ | ✅ |
| Remove or replace an attachment <!-- media.attachment_remove_replace --> | — | — | 🟡 | ✅ |
| Attachment limits <!-- media.attachment_constraints --> | ✅ | ❌ | ✅ | ✅ |
| Unavailable or expired file <!-- media.file_expiry --> | ✅ | ❌ | ✅ | ✅ |
| Download a result <!-- media.download_file --> | ✅ | ❌ | ✅ | ✅ |
| Scan pages with the camera <!-- media.document_scan --> | 🟡 | ❌ | 🔧 | ✅ |
| Edit scanned pages <!-- media.scan_page_edit --> | — | — | 🔧 | ✅ |
| PDF from a scan <!-- media.scan_pdf_export --> | — | — | 🔧 | ✅ |
| Discard an unfinished scan <!-- media.scan_discard --> | — | — | ✅ | ✅ |

[File inputs][api-fileinputs] · [Files API][api-files] · [Codex SDK inputs][sdk-python]

## Images and creativity

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Create an image <!-- images.create --> | ✅ | ❌ | ✅ | ✅ |
| Multiple images <!-- images.batch --> | ✅ | ❌ | 🔧 | ✅ |
| Created images library <!-- images.library --> | ❌ | ❌ | ✅ | ✅ |
| Full-screen image viewer <!-- images.gallery --> | — | — | ✅ | ✅ |
| Save and share images <!-- images.save_share --> | 🟡 | ❌ | ✅ | ✅ |
| Edit an image by prompt <!-- images.edit_general --> | ✅ | ❌ | 🔧 | ✅ |
| Precise image notes <!-- images.edit_precise_notes --> | 🟡 | ❌ | 🔧 | ✅ |
| Remove an image area <!-- images.remove_area --> | ✅ | ❌ | 🔧 | ✅ |
| Resize an image <!-- images.resize --> | 🟡 | ❌ | 🔧 | ✅ |
| Sketch as input <!-- images.sketch --> | 🟡 | ❌ | 🔧 | ✅ |
| Generation templates and styles <!-- images.templates --> | 🟡 | ❌ | 🔧 | ✅ |
| Image ideas and trends <!-- images.suggestions --> | 🟡 | ❌ | 🔧 | ✅ |
| Save a reference <!-- images.reference_save --> | 🟡 | ❌ | ⬜ | ✅ |
| Manage references <!-- images.reference_manage --> | 🟡 | ❌ | ⬜ | ✅ |
| Recreate an image with a reference <!-- images.reference_recreate --> | 🟡 | ❌ | 🔧 | ✅ |
| Personal face and full-body photos <!-- images.likeness --> | 🟡 | ❌ | ⬜ | ✅ |
| Share an image prompt template <!-- images.prompt_share --> | ❌ | ❌ | 🔧 | ✅ |
| Create a GIF <!-- images.gif_generation --> | ✅ | ❌ | ⬜ | ✅ |
| GIF playback and speed <!-- images.gif_viewer --> | — | — | ⬜ | ✅ |
| Save and link a GIF <!-- images.gif_save_share --> | 🟡 | ❌ | ⬜ | ✅ |
| Deferred image or GIF generation <!-- images.deferred_generation --> | 🟡 | ❌ | 🔧 | ✅ |
| Ready and limit reset notification <!-- images.generation_notifications --> | 🟡 | ❌ | 🔧 | ✅ |
| Game while generating <!-- images.waiting_game --> | — | — | ⬜ | ✅ |
| Create stickers <!-- images.sticker_create --> | 🟡 | ❌ | ⬜ | ✅ |
| Save stickers <!-- images.sticker_save --> | — | — | ⬜ | ✅ |
| WhatsApp sticker pack <!-- images.sticker_whatsapp --> | — | — | ⬜ | ✅ |
| Choose an image aspect ratio before generation <!-- images.composer_presets --> | 🟡 | ❌ | ⬜ | ✅ |

[Images API][api-images] · [API webhooks][api-webhooks] · [Images in ChatGPT][ios-images] · [GIFs and sticker packs][ios-release-notes]

## System integrations

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Siri and Shortcuts: ask <!-- integration.siri_ask --> | — | — | ⛔ | ✅ |
| Shortcuts: new chat and dictation <!-- integration.siri_start_chat --> | — | — | ⛔ | ✅ |
| Siri and Shortcuts: Voice <!-- integration.siri_voice --> | — | — | ⛔ | ✅ |
| Shortcuts: image and prompt <!-- integration.siri_images --> | — | — | ⛔ | ✅ |
| Shortcuts: open a project or chat <!-- integration.siri_project --> | — | — | ⛔ | ✅ |
| Shortcuts: open dot or message it <!-- integration.siri_dot --> | — | — | ⛔ | ✅ |
| Shortcuts: Codex, Remote and Work <!-- integration.siri_codex_work --> | — | — | ⛔ | ✅ |
| App icon quick actions <!-- integration.home_quick_actions --> | — | — | ⛔ | ✅ |
| ChatGPT shortcut buttons widget <!-- integration.widgets_shortcuts --> | — | — | ⛔ | ✅ |
| New chat and Voice widgets <!-- integration.widgets_chat_voice --> | — | — | ⛔ | ✅ |
| dot widget <!-- integration.widgets_dot --> | — | — | ⛔ | ✅ |
| Codex and usage widgets <!-- integration.widgets_codex --> | — | — | ⛔ | ✅ |
| Voice call Live Activity <!-- integration.live_activity_voice --> | — | — | ⛔ | ✅ |
| Work and dot Live Activity <!-- integration.live_activity_work_dot --> | — | — | ⛔ | ✅ |
| CarPlay: voice conversation <!-- integration.carplay_voice --> | — | — | ⛔ | ✅ |
| CarPlay: chats and projects <!-- integration.carplay_navigation --> | — | — | ⛔ | ✅ |
| CarPlay: start Voice automatically <!-- integration.carplay_preferences --> | — | — | ⛔ | ✅ |
| Receive from the Share menu <!-- integration.share_extension --> | — | — | ⛔ | ✅ |
| Ask ChatGPT action in other content <!-- integration.action_extension --> | — | — | ⛔ | ✅ |
| ChatGPT stickers in iMessage <!-- integration.imessage_stickers --> | — | — | ⛔ | ✅ |
| ChatGPT Search from Safari <!-- integration.safari_search --> | — | — | ⛔ | ✅ |
| Exclude a query from Safari redirect <!-- integration.safari_google_escape --> | — | — | ⛔ | ✅ |
| Open the app by link <!-- integration.url_routes --> | — | — | ✅ | ✅ |
| Hand off a conversation between devices <!-- integration.handoff --> | — | — | ⛔ | ✅ |
| Find projects in system search <!-- integration.project_spotlight --> | — | — | ⛔ | ✅ |
| Push notifications and tap-through <!-- integration.push_notifications --> | 🟡 | ❌ | ⬜ | ✅ |
| Rich push handling <!-- integration.rich_notifications --> | — | — | ⛔ | ✅ |
| Local response-ready notification <!-- integration.local_completion_notifications --> | 🟡 | ❌ | 🔧 | ✅ |
| Read Apple Calendar <!-- integration.calendar_read --> | 🟡 | ❌ | 🔧 | ✅ |
| Read Apple Reminders <!-- integration.reminders_read --> | 🟡 | ❌ | 🔧 | ✅ |
| Create reminders and lists <!-- integration.reminders_create --> | 🟡 | ❌ | 🔧 | ✅ |
| Search Apple Contacts <!-- integration.contacts_read --> | 🟡 | ❌ | ⬜ | ✅ |
| Add, change and delete contacts <!-- integration.contacts_mutate --> | 🟡 | ❌ | ⬜ | ✅ |
| Location for responses <!-- integration.location --> | 🟡 | ❌ | 🔧 | ✅ |
| Open a result in Spotify <!-- integration.spotify_callback --> | ❌ | ❌ | ⬜ | ✅ |

[WidgetKit][apple-widgetkit] · [ActivityKit][apple-activitykit] · [ChatGPT in CarPlay][ios-carplay] · [Spotify in ChatGPT][ios-spotify] · [Mobile release notes][ios-changelog] · [API tools][api-tools]

## Accessibility

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Accessible response text and links <!-- accessibility.voiceover_messages --> | — | — | ✅ | ✅ |
| Accessible media and drawing actions <!-- accessibility.controls --> | — | — | ✅ | ✅ |
| Large text support <!-- accessibility.large_text --> | — | — | ✅ | ✅ |

## Sign-in, sessions and security

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Sign in with email and password <!-- account.login.email_password --> | ❌ | 🟡 | ✅ | ✅ |
| Sign in with Google <!-- account.login.google --> | ❌ | 🟡 | ✅ | ✅ |
| Sign in with Apple <!-- account.login.apple --> | ❌ | 🟡 | ⛔ | ✅ |
| Phone sign-in or sign-up <!-- account.login.phone --> | ❌ | ❌ | ✅ | ✅ |
| Sign in with an emailed code <!-- account.login.email_code --> | ❌ | ❌ | ✅ | ✅ |
| Password recovery <!-- account.login.password_reset --> | ❌ | ❌ | ✅ | ✅ |
| Create an account <!-- account.signup --> | ❌ | ❌ | ✅ | ✅ |
| Continue without an account <!-- account.guest --> | ❌ | ❌ | 🔧 | ✅ |
| Sign in with a passkey <!-- account.login.passkey --> | ❌ | ❌ | ⛔ | ✅ |
| Authenticator app code <!-- account.mfa.authenticator --> | ❌ | 🟡 | ✅ | ✅ |
| Approve sign-in on another device <!-- account.mfa.push_approval --> | ❌ | 🟡 | ✅ | ✅ |
| Sign in with a recovery code <!-- account.mfa.recovery_code --> | ❌ | ❌ | ✅ | ✅ |
| Passkey as second factor <!-- account.mfa.passkey --> | ❌ | 🟡 | ⛔ | ✅ |
| Cancel and retry sign-in <!-- account.login.cancel_retry --> | ❌ | 🟡 | ✅ | ✅ |
| Add another account <!-- account.switch.add --> | ❌ | ❌ | 🔧 | ✅ |
| Switch accounts <!-- account.switch.select --> | ❌ | ❌ | 🔧 | ✅ |
| Sign out <!-- account.logout --> | ❌ | 🟡 | ✅ | ✅ |
| Restore session at launch <!-- account.session.restore --> | ❌ | 🟡 | ✅ | ✅ |
| Renew credentials <!-- account.session.renew --> | ❌ | 🟡 | ✅ | ✅ |
| Deactivated account screen <!-- account.deactivated --> | ❌ | ❌ | 🔧 | ✅ |
| Link ChatGPT to an external context <!-- account.link_external --> | ❌ | ❌ | ⬜ | ✅ |
| Re-confirm before changes <!-- account.security.reauth --> | ❌ | ❌ | ✅ | ✅ |
| Change password <!-- account.security.password_change --> | ❌ | ❌ | ✅ | ✅ |
| Change email <!-- account.security.email_change --> | ❌ | ❌ | ✅ | ✅ |
| Add or remove authenticator MFA <!-- account.security.mfa_setup --> | ❌ | ❌ | ✅ | ✅ |
| Add SMS MFA and backup phone <!-- account.security.mfa_sms --> | ❌ | ❌ | 🔧 | ✅ |
| Create a passkey or security key <!-- account.security.passkey_add --> | ❌ | ❌ | ⛔ | ✅ |
| List and delete passkeys <!-- account.security.passkey_manage --> | ❌ | ❌ | 🔧 | ✅ |
| Advanced account protection <!-- account.security.advanced --> | ❌ | ❌ | 🔧 | ✅ |
| Security activity log <!-- account.security.history --> | ❌ | ❌ | 🔧 | ✅ |
| Security recommendations <!-- account.security.recommendations --> | ❌ | ❌ | 🔧 | ✅ |
| Sessions and trusted devices <!-- account.sessions.list --> | ❌ | ❌ | ✅ | ✅ |
| Sign out a selected device <!-- account.sessions.revoke --> | ❌ | ❌ | ✅ | ✅ |
| Sign out on all devices <!-- account.sessions.revoke_all --> | ❌ | ❌ | ✅ | ✅ |
| Approve a sign-in request <!-- account.security.incoming_approval --> | ❌ | ❌ | ⬜ | ✅ |
| Microsoft and Intune sign-in <!-- account.login.microsoft --> | ❌ | ❌ | ⬜ | ✅ |
| Push as a verification method <!-- account.security.push_factor --> | ❌ | ❌ | ⬜ | ✅ |
| Recover access after losing MFA <!-- account.security.recovery --> | ❌ | ❌ | ✅ | ✅ |
| MFA settings unavailable under Advanced Security <!-- account.security.mfa_policy --> | ❌ | ❌ | ✅ | ✅ |

[Python SDK authentication][sdk-python] · [Sign in with Apple][apple-signin] · [Passkeys][apple-passkeys]

## Workspaces

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Choose a workspace <!-- workspace.select --> | 🟡 | ❌ | 🔧 | ✅ |
| Create a personal workspace <!-- workspace.personal_create --> | ❌ | ❌ | 🔧 | ✅ |
| Corporate SSO <!-- workspace.sso --> | 🟡 | ❌ | ⬜ | ✅ |
| Workspace members and management <!-- workspace.manage --> | 🟡 | ❌ | 🔧 | ✅ |
| Admin restrictions and workspace disabled <!-- workspace.policy_restrictions --> | 🟡 | ❌ | 🔧 | ✅ |

[API projects and organizations][api-projects]

## Subscriptions and limits

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| View and compare plans <!-- subscription.plans --> | 🟡 | ❌ | ✅ | ✅ |
| Buy or upgrade via Apple <!-- subscription.apple_purchase --> | ❌ | ❌ | ⬜ | ✅ |
| Buy or upgrade on the web <!-- subscription.web_purchase --> | ❌ | ❌ | 🔧 | ✅ |
| Restore purchases <!-- subscription.restore --> | ❌ | ❌ | ⬜ | ✅ |
| Manage or cancel a subscription <!-- subscription.manage_cancel --> | ❌ | ❌ | 🔧 | ✅ |
| Payment errors and keeping access <!-- subscription.billing_failure --> | ❌ | ❌ | 🔧 | ✅ |
| Trials and personal offers <!-- subscription.trials_offers --> | ❌ | ❌ | 🔧 | ✅ |
| Student offer <!-- subscription.student_offer --> | ❌ | ❌ | ⬜ | ✅ |
| Credits and extra access <!-- subscription.credits_balance_purchase --> | 🟡 | ❌ | ⬜ | ✅ |

[API pricing][api-pricing] · [Codex plan access][ios-codex-plan]

## Getting started

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Tour after getting a plan <!-- onboarding.paid_features --> | — | — | 🔧 | ✅ |
| Personalized starting conversation <!-- onboarding.guided_conversation --> | 🟡 | ❌ | 🔧 | ✅ |
| Choose theme and voice in onboarding <!-- onboarding.theme_voice --> | 🟡 | ❌ | 🔧 | ✅ |
| Teen introduction to features <!-- onboarding.teen --> | — | — | 🔧 | ✅ |

[Responses API][api-responses] · [Realtime API][api-realtime]

## Settings and personalization

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Custom instructions <!-- preferences.instructions --> | 🟡 | 🟡 | 🟡 | ✅ |
| Personalization profile <!-- preferences.profile --> | ❌ | ❌ | 🟡 | ✅ |
| Base style and tone <!-- preferences.personality --> | 🟡 | 🟡 | 🟡 | ✅ |
| Response characteristics <!-- preferences.characteristics --> | 🟡 | 🟡 | 🟡 | ✅ |
| Visual answers and simple view <!-- preferences.visual_answers --> | 🟡 | ❌ | 🔧 | ✅ |
| Automatic web search <!-- preferences.auto_web_search --> | 🟡 | ❌ | ✅ | ✅ |
| Image generation setting <!-- preferences.image_creation --> | 🟡 | ❌ | ✅ | ✅ |
| Appearance theme <!-- preferences.appearance --> | — | — | ✅ | ✅ |
| Accent color <!-- preferences.accent --> | — | — | 🔧 | ✅ |
| App language <!-- preferences.language --> | — | — | ✅ | ✅ |
| Haptic feedback <!-- preferences.haptics --> | — | — | ⬜ | ✅ |
| Start screen <!-- preferences.start_screen --> | — | — | 🔧 | ✅ |
| Text autocorrect <!-- preferences.spelling --> | — | — | 🔧 | ✅ |
| Notification categories <!-- preferences.notifications --> | — | — | 🔧 | ✅ |
| Device storage and clearing cache <!-- preferences.cache_storage --> | — | — | ✅ | ✅ |
| Help and about <!-- preferences.help_about --> | — | — | 🔧 | ✅ |

[Responses API][api-responses] · [API tools][api-tools] · [Python SDK options][sdk-python]

## Memory

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Saved memory <!-- memory.enable --> | 🟡 | ❌ | 🟡 | ✅ |
| Reference chat history <!-- memory.history_reference --> | 🟡 | 🟡 | 🟡 | ✅ |
| Browser memory <!-- memory.browser_reference --> | ❌ | ❌ | ⬜ | ✅ |
| List and search saved memories <!-- memory.legacy_list_search --> | 🟡 | ❌ | ✅ | ✅ |
| Delete a memory <!-- memory.delete_one --> | 🟡 | ❌ | ✅ | ✅ |
| Delete all memories <!-- memory.delete_all --> | 🟡 | ❌ | ✅ | ✅ |
| Priority and automatic management <!-- memory.priority --> | 🟡 | ❌ | ✅ | ✅ |
| Memory capacity status <!-- memory.capacity --> | 🟡 | ❌ | ✅ | ✅ |
| Memory summary <!-- memory.summary --> | 🟡 | ❌ | 🔧 | ✅ |
| Refresh the memory summary <!-- memory.summary_refresh --> | 🟡 | ❌ | 🔧 | ✅ |
| Correct the memory summary <!-- memory.summary_correct --> | 🟡 | ❌ | 🔧 | ✅ |
| Delete and turn off new memory <!-- memory.summary_clear_disable --> | 🟡 | ❌ | 🔧 | ✅ |
| Switch between new and old memory <!-- memory.experience_switch --> | 🟡 | ❌ | 🔧 | ✅ |
| Memory sources in a response <!-- memory.citations --> | 🟡 | ❌ | ✅ | ✅ |
| Feedback on memory used <!-- memory.citation_feedback --> | ❌ | ❌ | ✅ | ✅ |

[Agents API memory and history][api-memory] · [Memory in ChatGPT][ios-memory]

## Privacy and data controls

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Privacy center <!-- privacy.center --> | ❌ | ❌ | ✅ | ✅ |
| Use chats to improve models <!-- privacy.training.text --> | 🟡 | ❌ | 🟡 | ✅ |
| Audio and video training <!-- privacy.training.audio_video --> | 🟡 | ❌ | 🟡 | ✅ |
| Export account data <!-- privacy.export --> | 🟡 | ❌ | ✅ | ✅ |
| Delete account <!-- privacy.delete_account --> | 🟡 | ❌ | ✅ | ✅ |
| Privacy Portal and data requests <!-- privacy.requests_help --> | ❌ | ❌ | ✅ | ✅ |
| Precise location controls <!-- privacy.location_controls --> | 🟡 | ❌ | ✅ | ✅ |
| Apps with contact info access <!-- privacy.apps_access --> | 🟡 | ❌ | ✅ | ✅ |
| Connected app read and action permissions <!-- privacy.apps_permissions --> | 🟡 | ❌ | ✅ | ✅ |
| Cloud browser access rules <!-- privacy.cloud_browser_permissions --> | 🟡 | ❌ | ⬜ | ✅ |
| Cloud browser verification codes <!-- privacy.cloud_browser_email_codes --> | 🟡 | ❌ | ⬜ | ✅ |
| Clear cloud browser cookies <!-- privacy.cloud_browser_cookies --> | 🟡 | ❌ | ⬜ | ✅ |
| Lockdown mode <!-- privacy.lockdown --> | ❌ | ❌ | ⬜ | ✅ |
| Account PIN for locked chats <!-- privacy.locked_pin_create --> | ❌ | ❌ | ✅ | ✅ |
| Change Account PIN <!-- privacy.locked_pin_change --> | ❌ | ❌ | ✅ | ✅ |
| Reset PIN and delete locked chats <!-- privacy.locked_pin_reset --> | ❌ | ❌ | ✅ | ✅ |
| Biometric access to locked chats <!-- privacy.locked_biometrics --> | — | — | ⛔ | ✅ |
| Lockout after PIN errors <!-- privacy.locked_retry_limits --> | ❌ | ❌ | ✅ | ✅ |
| Ad personalization <!-- privacy.ads_personalization --> | ❌ | ❌ | 🔧 | ✅ |
| Ad history and topics <!-- privacy.ads_history --> | ❌ | ❌ | 🔧 | ✅ |
| Delete ad data <!-- privacy.ads_delete --> | ❌ | ❌ | 🔧 | ✅ |
| Work network access <!-- privacy.work_network --> | 🟡 | ❌ | ⬜ | ✅ |
| Reset the ChatGPT Work environment <!-- privacy.work_reset --> | 🟡 | ❌ | ⬜ | ✅ |

[API data controls][api-data] · [Hosted browser][api-browser] · [Agents API][api-agents] · [LocalAuthentication][apple-auth]

## Family, age and support

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Age status and extra restrictions <!-- safety.age_status --> | 🟡 | ❌ | ✅ | ✅ |
| Age verification <!-- safety.age_verify --> | ❌ | ❌ | ✅ | ✅ |
| Apple age signal <!-- safety.apple_age_signal --> | ❌ | ❌ | ⛔ | ✅ |
| Extra sensitive content limits <!-- safety.sensitive_content --> | 🟡 | ❌ | 🟡 | ✅ |
| Parent and teen link <!-- safety.family_link --> | ❌ | ❌ | 🔧 | ✅ |
| Manage family invitations <!-- safety.family_invites --> | ❌ | ❌ | 🔧 | ✅ |
| Family members and managed settings <!-- safety.family_members --> | ❌ | ❌ | 🔧 | ✅ |
| Unlink a family connection <!-- safety.family_unlink --> | ❌ | ❌ | 🔧 | ✅ |
| Quiet Hours and repeating blocks <!-- safety.quiet_hours --> | ❌ | ❌ | 🔧 | ✅ |
| Study Mode schedule <!-- safety.study_hours --> | ❌ | ❌ | 🔧 | ✅ |
| Parent alerts for serious risk <!-- safety.parent_alerts --> | ❌ | ❌ | ⬜ | ✅ |
| Move to adult mode <!-- safety.age_graduation --> | ❌ | ❌ | 🔧 | ✅ |
| Trusted contact for support <!-- safety.trusted_contact_invite --> | ❌ | ❌ | 🔧 | ✅ |
| Respond to a trusted contact invite <!-- safety.trusted_contact_respond --> | ❌ | ❌ | 🔧 | ✅ |
| Trusted contact status and removal <!-- safety.trusted_contact_manage --> | ❌ | ❌ | 🔧 | ✅ |
| Personal note to a trusted contact <!-- safety.trusted_contact_note --> | ❌ | ❌ | ⬜ | ✅ |
| Trusted contact risk alert <!-- safety.trusted_contact_alert --> | ❌ | ❌ | ⬜ | ✅ |

[API safety best practices][api-safety] · [Declared Age Range][apple-age]

## Shopping, business and ads

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Shopping home <!-- shopping.home --> | ❌ | ❌ | 🔧 | ✅ |
| Product cards and offers <!-- shopping.products --> | 🟡 | ❌ | 🔧 | ✅ |
| Search for products using a photo <!-- shopping.visual_search --> | 🟡 | ❌ | ⬜ | ✅ |
| Virtual try-on <!-- shopping.virtual_try_on --> | 🟡 | ❌ | ⬜ | ✅ |
| Checkout <!-- shopping.checkout --> | ❌ | ❌ | ⬜ | ✅ |
| Shipping address <!-- shopping.shipping --> | ❌ | ❌ | ⬜ | ✅ |
| Order payment <!-- shopping.payment --> | ❌ | ❌ | ⬜ | ✅ |
| Phone verification at checkout <!-- shopping.phone_verification --> | ❌ | ❌ | ⬜ | ✅ |
| Orders list and details <!-- shopping.orders --> | ❌ | ❌ | 🔧 | ✅ |
| Seller or business profile <!-- shopping.business_profile --> | ❌ | ❌ | 🔧 | ✅ |
| Chat with a business agent <!-- shopping.business_chat --> | 🟡 | ❌ | 🔧 | ✅ |
| Report a business profile <!-- shopping.business_feedback --> | ❌ | ❌ | 🔧 | ✅ |
| Ad cards in responses <!-- shopping.ads --> | ❌ | ❌ | ⬜ | ✅ |
| Hide an ad <!-- shopping.ad_hide --> | ❌ | ❌ | 🔧 | ✅ |
| Why you see an ad <!-- shopping.ad_transparency --> | ❌ | ❌ | 🔧 | ✅ |

[Agentic Commerce][api-commerce] · [API tools][api-tools] · [Shopping with ChatGPT Search][ios-shopping]

## dot

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Meet and create dot <!-- companion.onboarding --> | ❌ | ❌ | ⬜ | ✅ |
| dot and pet appearance <!-- companion.avatar --> | ❌ | ❌ | ⬜ | ✅ |
| Chat with dot <!-- companion.conversation --> | 🟡 | ❌ | ⬜ | ✅ |
| Call dot <!-- companion.call --> | 🟡 | ❌ | ⬜ | ✅ |
| dot call transcript <!-- companion.call_transcript --> | 🟡 | ❌ | 🔧 | ✅ |
| dot updates and replies via notifications <!-- companion.notifications --> | ❌ | ❌ | ⬜ | ✅ |
| dot profile and account details <!-- companion.profile --> | ❌ | ❌ | 🔧 | ✅ |
| dot connected apps <!-- companion.apps --> | 🟡 | ❌ | ⬜ | ✅ |
| dot questions and action approvals <!-- companion.app_elicitation --> | 🟡 | ❌ | ⬜ | ✅ |
| Suggestions from connected apps <!-- companion.proactive --> | 🟡 | ❌ | ⬜ | ✅ |
| Assistant browser <!-- companion.browser --> | 🟡 | ❌ | ⬜ | ✅ |
| Email code autofill permission <!-- companion.browser_email_otp --> | 🟡 | ❌ | ⬜ | ✅ |
| Assistant computer and connected computers <!-- companion.computer --> | 🟡 | ❌ | ⬜ | ✅ |
| Revoke dot computer access <!-- companion.computer_revoke --> | 🟡 | ❌ | 🔧 | ✅ |
| Reach dot via Slack <!-- companion.slack_teams --> | ❌ | ❌ | ⬜ | ✅ |
| Pair a phone for dot messages <!-- companion.phone_pairing --> | ❌ | ❌ | ⬜ | ✅ |
| Remove a paired dot phone <!-- companion.phone_remove --> | ❌ | ❌ | 🔧 | ✅ |
| dot contact card <!-- companion.contact_card --> | ❌ | ❌ | ⬜ | ✅ |
| Assistant memory <!-- companion.memory --> | 🟡 | ❌ | 🔧 | ✅ |
| Files exchanged with dot <!-- companion.library --> | 🟡 | ❌ | ⬜ | ✅ |
| dot results and activity <!-- companion.activity_outputs --> | 🟡 | ❌ | 🔧 | ✅ |
| dot scheduled tasks <!-- companion.schedule_details --> | 🟡 | ❌ | 🔧 | ✅ |
| Manage a dot scheduled task <!-- companion.schedule_actions --> | 🟡 | ❌ | 🔧 | ✅ |
| Pause and resume dot <!-- companion.pause_resume --> | 🟡 | ❌ | 🔧 | ✅ |
| dot custom action rules <!-- companion.custom_rules --> | 🟡 | ❌ | 🔧 | ✅ |
| Delete dot <!-- companion.delete --> | 🟡 | ❌ | 🔧 | ✅ |

[Agents API][api-agents] · [Hosted browser][api-browser] · [API automations][api-automations] · [Realtime API][api-realtime] · [Getting started with your dot][ios-dot] · [Custom rules][ios-dot-controls] · [Mobile entry points][ios-dot-channels]

## Codex and remote work

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Codex section <!-- codex.home --> | 🟡 | 🟡 | ✅ | ✅ |
| Pair by QR or code <!-- codex.pair --> | ❌ | ❌ | 🟡 | ✅ |
| Manual SSH connection <!-- codex.ssh --> | ❌ | ❌ | ✅ | ✅ |
| Manage connections <!-- codex.connections --> | ❌ | ❌ | ✅ | ✅ |
| Cloud environments <!-- codex.cloud --> | 🟡 | ❌ | ✅ | ✅ |
| Cloud task computers <!-- codex.computers --> | 🟡 | ❌ | ⬜ | ✅ |
| New task <!-- codex.new-task --> | 🟡 | ✅ | ✅ | ✅ |
| Task list, filters and sorting <!-- codex.task-list --> | 🟡 | 🟡 | ✅ | ✅ |
| Task history and reconnection <!-- codex.transcript --> | 🟡 | 🟡 | ✅ | ✅ |
| Rename a task <!-- codex.rename --> | 🟡 | ✅ | ⬜ | ✅ |
| Task archive <!-- codex.archive --> | 🟡 | ✅ | 🟡 | ✅ |
| Model, reasoning and speed <!-- codex.model --> | 🟡 | ✅ | ✅ | ✅ |
| Codex response personality <!-- codex.personality --> | 🟡 | ❌ | ⬜ | ✅ |
| Plan mode <!-- codex.plan --> | 🟡 | 🟡 | ✅ | ✅ |
| Task goal and budget <!-- codex.goals --> | 🟡 | 🔌 | ✅ | ✅ |
| Approve actions <!-- codex.approvals --> | 🟡 | 🟡 | ✅ | ✅ |
| Permission policy <!-- codex.approval-policy --> | 🟡 | 🟡 | ✅ | ✅ |
| Network approval <!-- codex.network-approval --> | 🟡 | 🟡 | ✅ | ✅ |
| Commands and terminals <!-- codex.commands --> | 🟡 | 🟡 | ✅ | ✅ |
| File changes in the transcript <!-- codex.file-changes --> | 🟡 | ✅ | ✅ | ✅ |
| Remote file browser <!-- codex.files --> | 🟡 | 🔌 | ✅ | ✅ |
| Working project directory <!-- codex.workspace --> | 🟡 | ✅ | ✅ | ✅ |
| View diff <!-- codex.diff --> | 🟡 | 🟡 | ✅ | ✅ |
| Code review and comments <!-- codex.review --> | 🟡 | 🟡 | ✅ | ✅ |
| Start and manage worktree tasks <!-- codex.worktree --> | 🟡 | 🟡 | ✅ | ✅ |
| Photos and attachments in a task <!-- codex.attachments --> | 🟡 | ✅ | ✅ | ✅ |
| Codex voice control <!-- codex.voice --> | 🟡 | ❌ | ⬜ | ✅ |
| Remote desktop <!-- codex.desktop --> | 🟡 | ❌ | ⬜ | ✅ |
| Subagent tasks <!-- codex.subagents --> | 🟡 | 🟡 | ✅ | ✅ |
| Collaboration and input requests <!-- codex.collaboration --> | 🟡 | 🟡 | ✅ | ✅ |
| MCP and external tools <!-- codex.mcp --> | 🟡 | 🟡 | ✅ | ✅ |
| Hooks summary <!-- codex.hooks --> | ❌ | 🔌 | ⬜ | ✅ |
| Rich task output <!-- codex.rich-output --> | 🟡 | 🟡 | ⬜ | ✅ |
| Rate and report a problem <!-- codex.feedback --> | ❌ | 🔌 | ⬜ | ✅ |
| Codex profile and stats <!-- codex.profile --> | 🟡 | 🟡 | ⬜ | ✅ |
| Codex local lock <!-- codex.local-lock --> | — | — | ⛔ | ✅ |
| Codex device check <!-- codex.secure-setup --> | ❌ | ❌ | ⛔ | ✅ |

[Codex SDK][sdk-guide] · [Python SDK reference][sdk-python] · [TypeScript SDK reference][sdk-ts] · [Codex App Server][sdk-appserver] · [Codex on mobile][ios-codex] · [Worktree tasks on mobile][ios-codex-worktrees] · [ChatGPT X Codex screens][x-codex]

## Health

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Health section <!-- health.entry --> | ❌ | ❌ | ⬜ | ✅ |
| Health eligibility and age <!-- health.eligibility --> | ❌ | ❌ | ⬜ | ✅ |
| Health consent and connection <!-- health.onboarding --> | ❌ | ❌ | ⬜ | ✅ |
| Health conversation <!-- health.chat --> | 🟡 | ❌ | ⬜ | ✅ |
| Medical records and sources <!-- health.records --> | ❌ | ❌ | ⬜ | ✅ |
| Health summary <!-- health.summary --> | 🟡 | ❌ | ⬜ | ✅ |
| Connect Apple Health <!-- health.healthkit --> | ❌ | ❌ | ⛔ | ✅ |
| Health history and incremental sync <!-- health.sync --> | ❌ | ❌ | ⛔ | ✅ |
| Apple Health access management <!-- health.access --> | ❌ | ❌ | ⛔ | ✅ |
| Review Apple Health sync status <!-- health.diagnostics --> | ❌ | ❌ | ⬜ | ✅ |
| Health memory <!-- health.memory --> | ❌ | ❌ | ⬜ | ✅ |
| Turn off Health and data <!-- health.disable --> | ❌ | ❌ | ⬜ | ✅ |

[Health in ChatGPT][ios-health] · [HealthKit][apple-health] · [Responses API][api-responses]

## Finances

| Feature | API | Codex SDK | ChatGPT X | Official iOS App |
|---|---|---|---|---|
| Finances section <!-- finance.entry --> | ❌ | ❌ | ⬜ | ✅ |
| Finance conversations <!-- finance.chat --> | 🟡 | ❌ | ⬜ | ✅ |
| Connect financial accounts <!-- finance.connect --> | ❌ | ❌ | ⬜ | ✅ |
| Accounts and asset categories <!-- finance.accounts --> | 🟡 | ❌ | ⬜ | ✅ |
| Connection status and repair <!-- finance.sync --> | ❌ | ❌ | ⬜ | ✅ |
| Remove an account connection <!-- finance.remove --> | ❌ | ❌ | ⬜ | ✅ |
| Transactions and categories <!-- finance.transactions --> | 🟡 | ❌ | ⬜ | ✅ |
| Customize the finance dashboard <!-- finance.dashboard --> | ❌ | ❌ | ⬜ | ✅ |
| Hide amounts <!-- finance.sensitive-values --> | ❌ | ❌ | ⬜ | ✅ |
| Credit score and factors <!-- finance.credit --> | 🟡 | ❌ | ⬜ | ✅ |
| Verify identity to connect credit data <!-- finance.identity --> | ❌ | ❌ | ⬜ | ✅ |
| Finance memory <!-- finance.memory --> | ❌ | ❌ | ⬜ | ✅ |
| Apple Wallet data via FinanceKit <!-- finance.wallet --> | ❌ | ❌ | ⛔ | ✅ |

[Finances in ChatGPT][ios-finances] · [FinanceKit][apple-finance] · [Responses API][api-responses]

[api-responses]: https://developers.openai.com/api/reference/responses/overview
[api-conversations]: https://developers.openai.com/api/reference/resources/conversations
[api-agents]: https://developers.openai.com/api/docs/guides/agents-api/overview
[api-models]: https://developers.openai.com/api/docs/models
[api-tools]: https://developers.openai.com/api/docs/guides/tools
[api-research]: https://developers.openai.com/api/docs/models/o3-deep-research
[api-web]: https://developers.openai.com/api/docs/guides/tools-web-search
[api-code]: https://developers.openai.com/api/docs/guides/tools-code-interpreter
[api-mcp]: https://developers.openai.com/api/docs/guides/tools-connectors-mcp
[api-browser]: https://developers.openai.com/api/docs/guides/agents-api/tools/computer-use
[api-automations]: https://developers.openai.com/api/docs/guides/agents-api/sessions/automations
[api-webhooks]: https://developers.openai.com/api/docs/guides/webhooks
[api-memory]: https://developers.openai.com/api/docs/guides/agents-api/sessions/memory-and-history
[api-projects]: https://developers.openai.com/api/reference/resources/admin/subresources/organization/subresources/projects
[api-files]: https://developers.openai.com/api/reference/resources/files
[api-fileinputs]: https://developers.openai.com/api/docs/guides/file-inputs
[api-filesearch]: https://developers.openai.com/api/docs/guides/tools-file-search
[api-realtime]: https://developers.openai.com/api/docs/guides/realtime
[api-transcription]: https://developers.openai.com/api/docs/guides/speech-to-text
[api-speech]: https://developers.openai.com/api/docs/guides/text-to-speech
[api-images]: https://developers.openai.com/api/docs/guides/image-generation
[api-pricing]: https://developers.openai.com/api/docs/pricing
[api-data]: https://developers.openai.com/api/docs/guides/your-data
[api-safety]: https://developers.openai.com/api/docs/guides/safety-best-practices
[api-commerce]: https://developers.openai.com/commerce/guides/overview
[sdk-guide]: https://learn.chatgpt.com/docs/codex-sdk
[sdk-python]: https://github.com/openai/codex/blob/main/sdk/python/docs/api-reference.md
[sdk-ts]: https://github.com/openai/codex/tree/main/sdk/typescript
[sdk-appserver]: https://learn.chatgpt.com/docs/app-server
[ios-tasks]: https://help.openai.com/en/articles/10291617-scheduled-tasks-in-chatgpt
[ios-projects]: https://help.openai.com/en/articles/10169521-projects-in-chatgpt
[ios-voice]: https://help.openai.com/en/articles/20001274-chatgpt-voice
[ios-memory]: https://help.openai.com/en/articles/8590148-memory-in-chatgpt
[ios-work]: https://help.openai.com/en/articles/20001275-chatgpt-work-and-codex
[ios-codex]: https://learn.chatgpt.com/docs/mobile
[ios-codex-plan]: https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan
[ios-health]: https://help.openai.com/en/articles/20001036-health-in-chatgpt
[ios-finances]: https://help.openai.com/en/articles/20001222-finances-in-chatgpt
[apple-replaykit]: https://developer.apple.com/documentation/replaykit
[apple-widgetkit]: https://developer.apple.com/documentation/widgetkit
[apple-activitykit]: https://developer.apple.com/documentation/activitykit
[apple-signin]: https://developer.apple.com/sign-in-with-apple/
[apple-passkeys]: https://developer.apple.com/documentation/authenticationservices/supporting-passkeys
[apple-auth]: https://developer.apple.com/documentation/localauthentication
[apple-age]: https://developer.apple.com/documentation/declaredagerange
[apple-health]: https://developer.apple.com/documentation/healthkit
[apple-finance]: https://developer.apple.com/documentation/financekit
[x-codex]: codex-ui.md#in-the-app-18-november-2026
[x-library]: ../ios/ui/library/CGXRemoteLibrary.m#L118-L138
[ios-shared-tasks]: https://help.openai.com/en/articles/7925741-sharing-conversations-and-scheduled-tasks-in-chatgpt
[ios-library]: https://help.openai.com/en/articles/20001052-using-library-to-manage-files-in-chatgpt
[ios-images]: https://help.openai.com/en/articles/11084440-images-in-chatgpt
[ios-release-notes]: https://help.openai.com/en/articles/6825453-chatgpt-release-notes
[ios-carplay]: https://help.openai.com/en/articles/20001153-using-chatgpt-in-carplay
[ios-spotify]: https://newsroom.spotify.com/2025-10-06/spotify-personalized-prompts-chatgpt/
[ios-changelog]: https://learn.chatgpt.com/docs/changelog
[ios-shopping]: https://help.openai.com/en/articles/11128490-shopping-with-chatgpt-search
[ios-dot]: https://help.openai.com/en/articles/20001530-getting-started-with-your-dot
[ios-dot-controls]: https://learn.chatgpt.com/docs/dots/controls
[ios-dot-channels]: https://learn.chatgpt.com/docs/dots/channels
[ios-codex-worktrees]: https://learn.chatgpt.com/docs/environments/git-worktrees
[ios-cloud-browser]: https://help.openai.com/en/articles/20001280-using-cloud-browser-in-chatgpt
