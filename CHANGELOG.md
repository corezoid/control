# Changelog

All notable changes to this project will be documented in this file.

## [0.3.84] - 2026-12-23
### Helm changes

- Applications versions:
  - server - 5.195.4
  - frontend - 5.195.0
  - realtime - 3.23.0
  - control-tasks - 2.98.0
  - widget - v1.112.0
  - claude-code-api - 1.20.0
  - ctrl-sim-api - 0.21.0
  - ctrl-ai-hermes - 0.21.0
  - ufs - 1.6.0
  - sim-vector - 1.6.0
  - mf-api - 1.0.8
- CE-16618: `global.control.transactionsTextSearch.enabled` (default `true`), next to `systemAccounts` and rendered into
  the configs of the server and sim-api. `false` switches off the search of transactions and transfers by the text of a
  comment: the UI hides it, the API answers 400 to a text and new rows store no `title_search`, so that its GIN indexes
  can be dropped on hosts where they slow the INSERTs down. Needs server 5.196+. Order: set `false` → restart → drop the
  indexes by the runbook (pong-server `docs/runbooks/transactions-text-search.md`). sim-api does not support the switch
  yet and still searches by the text: do not drop the indexes on a host where sim-api runs.
- pgbouncer: startup probe with a real query (`select 1` through pgbouncer). A rolling update keeps the previous pods until the
  new one can log in to the database.
- CE-16167: `global.control.server.config.speech` (`url`, `model`, `voice`, `secret`): speech through LiteLLM for the
  narrator of the graph (`POST /api/1.0/speech` of the server). The virtual key comes from the Secret `speech.secret.name`,
  optionally rendered from the secret store (`speech.secret.externalSecret.remoteKey`), as `SPEECH_API_KEY`; it is not in
  the ConfigMap. Use the in-cluster `http://` address of LiteLLM: the server refuses private addresses over https.
  Nothing is rendered without the key.
- ingress: `global.control.ingress.apiPathType` sets the pathType of `/api/2.0` and the download paths. The default depends
  on the controller: `Prefix` on an AWS ALB (`className` or, without a class, the `alb.ingress.kubernetes.io/*`
  annotations), where `ImplementationSpecific` is an exact match; `ImplementationSpecific` elsewhere, as before:
  ingress-nginx 1.12+ refuses `/api/2.0` under `Prefix`.
- sim-tei: `global.control.simTei.allowSourceRange` (comma-separated CIDRs) moves `teiDomain` to an Ingress of its own,
  open only to that list; `global.control.simTei.internal: true` makes sim-vector call TEI inside the cluster even when
  `teiDomain` is set. Without the keys the render does not change.
- `values.yaml`: placeholders (`YOUR_*`) instead of the default `apiSecret`, `googleApiKey`, `superAdminApiKey`, `auth.key`,
  Gmail client and `admin_bearer_token_secret`. Set your own values: an install that relied on the defaults gets the placeholders.
- CE-16631: preparation for images newer than 0.21.0, where only LiteLLM keeps the AI Console's cost and limits.
  - **Added** `HERMES_MODEL_PUBLIC_URL` (empty by default) to `global.control.ctrl_ai_hermes.env` and `.long.env`: the public
    address of the LiteLLM as Single Account names it. With those images set it wherever `HERMES_MODEL_UPSTREAM_URL` is an
    in-cluster address: without it the gateway refuses people's keys.
  - `HERMES_MODEL_BUDGET_USD` / `HERMES_MODEL_BUDGET_WINDOW_HOURS` keep their defaults: the image of this release (0.21.0)
    has its own spend fuse. Newer images ignore them.
  - Those images require `HERMES_CREDENTIAL_KEY` in the Secret and `ai.hermes.runCredentialUrl`/`runCredentialToken` in
    sim-api; in `ctrl_sim_api.config.ai` they read only `maxRunsPerHour` of `budget` and ignore `long.kindDefaults.usdPerHour`.
  - Dashboard `ai-console.json`: panels of the stand budget and of the estimate are gone; settlement and owner-key panels added.
- CE-16500: `global.control.ctrl_sim_api.config.market` is passed to sim-api's config as is — the graph templates
  Market (`workspaceId`, `graphRef`, `remotes`, `serveTo`, `graphInstallerGroups`; sim-api docs/api/market.md).
  `remotes` and `serveTo` name `peers.trusted` entries, so the pair secret stays where `peers` keeps it. Nothing is
  rendered without the key.
- CE-16560 restores iOS Universal Links for mw.simulator.company and sim.simulator.company
  when the legacy AASA excludes missing session parameters. The frontend serves the
  extensionless association file as JSON. Set both `tmpsid` and `jwt` exclusions to `?*`
  in environment values so the compatibility rule becomes a no-op.
- `global.control.auth.keyNextSecret` (`name`, `key`): a second shared key from a pre-created Secret, accepted by server, sim-api, control-tasks, ufs, mf-api and sim-vector while the key is being replaced. Nothing is rendered while the name is empty (default). Roll out images that know the field first.
- pgbouncer-control now uses `hub.corezoid.com/public/pgbouncer:1.26.2-alpine3.25-1` (company image, pgbouncer 1.26.2, `USERLIST_PLAIN=true` so server auth works with md5 and SCRAM role passwords) instead of frozen `utils/bitnami/pgbouncer:latest`; env switched to the new image contract (`DB_*`, `POOL_MODE`, `AUTH_TYPE`, ...).
- CE-16543 (server, Redis egress): pong can read the large cache keys (`actor_`, `form_`, `accessRulesAll_`,
  `accountLinkedActors_`, `actorAttachments_`) from a Redis replica. Set
  `global.control.server.config.redisReplica.host` (standalone redis: the replica or the ElastiCache **reader
  endpoint**; port defaults to 6379) or `.nodes` (with `global.redis.cluster`: seed nodes of a second cluster
  client that reads each slot's replica). The address is the switch: without it nothing is rendered and pong reads
  the primary. Password and db are those of `redis`.
- Rollout per pod: `redisReplica.canaryReplicas: N` keeps the main server Deployment on the primary and renders
  `server-redis-replica-canary-deployment` (N pods, server labels plus `track: redis-replica-canary`, so the Service
  sends them their share) with its own `server-redis-replica-canary-configmap`. Both are built from the main
  `configmap.yaml` / `deployment.yaml`. Dev → `canaryReplicas: 1` on prod → drop `canaryReplicas` (all pods);
  rollback = drop `redisReplica`.
- Needs pong-server develop with CE-16543 (older images ignore `redisReplica`). Charts without `redisReplica` render
  as before.
- CE-16542 (control-tasks): control-tasks calls control's papi inside the cluster —
  `CONTROL_HOST=server-service:<global.control.serverPort>`, `CONTROL_PROTOCOL=http` — instead of the public
  domain (out through NAT, back through the ALB/WAF and the ingress). The frontend nginx sends `/papi` to
  `server-service` unchanged, downloads included (`server` serves `/papi/1.0/download` and `/sip/download`
  itself), so the paths stay the same.
- To keep the old address (or point elsewhere): `global.control.control_tasks.controlHost: <host[:port]>`,
  `controlProtocol` defaults to `global.control.protocol` (https) then.
- CE-16514 (AI functions, kind discovery): a long instance of `ctrl-ai-hermes` can serve **every** profile of the
  profiles image instead of one. Set `long.instances.<name>.profiles: kinds | estimates | all` (and `profile: ""`
  to drop the chart's default). Then:
  - the init container copies the whole `/profiles/` into `/opt/long-profiles`, not one profile into `/opt/long-profile`;
  - the gateway gets `HERMES_PROFILES_DIR=/opt/long-profiles` and `HERMES_PROFILES_SELECT=<profiles>` instead of
    `HERMES_PROFILE` / `HERMES_PROFILE_DIR`. It serves each profile at `/p/<profile>` and lists them at
    `:8643/v1/profiles`. sim-api discovers the kinds there (`ai.long.kindDefaults`, shards without `profile`).
  - `kinds` serves every profile except `<kind>-estimation` (the iterations pod), `estimates` serves only those
    (the estimates pod), `all` serves both.
- `profile` and `profiles` exclude each other: setting both, neither, or a `profiles` value other than these three
  fails the render. Write `profile: ""`, not `null`: a null under `global` does not remove the chart's default.
- Needs the `ctrl-ai-hermes` image from sim-api `develop` e66a7f58 or later, which reads `HERMES_PROFILES_DIR`.
- Stands that keep `profile` (the default: `extraction` / `extraction-estimation`) render as before.
- Security patch for the frontend.
- pgbouncer and ctrl-sim-api: PodDisruptionBudget and node spread, both on by default, so that one
  node event does not restart both pgbouncer pods at once.
  - pgbouncer: `global.db.bouncer_pdb` (`enabled: true`) and `global.db.bouncer_topologySpread: true`.
  - ctrl-sim-api: `ctrl_sim_api.pdb.enabled` is now `true`; `ctrl_sim_api.topologySpread: true`.
  - A PDB with neither `minAvailable` nor `maxUnavailable` is now `maxUnavailable: 1` (was `minAvailable: 1`),
    so a one-replica install can still drain its node. A `minAvailable` you set is kept. On k8s 1.27+ the PDB
    has `unhealthyPodEvictionPolicy: AlwaysAllow`, so crash-looping replicas do not hang a drain.
  - The spread is soft (`ScheduleAnyway`, `kubernetes.io/hostname`) and acts at scheduling time: pods that
    already share a node move on the next rollout. The PDB covers voluntary evictions (drains, autoscaler),
    not node failures.
  - Needs k8s 1.21+ (`policy/v1`). To turn off: `pdb.enabled: false` / `bouncer_pdb.enabled: false`,
    `topologySpread: false` / `bouncer_topologySpread: false`.
- CE-16456 (search): ctrl-sim-api accepts the optional key `ctrl_sim_api.config.search` (`queryLog.enabled`,
  `queryLog.sampleRate`, `feedback.enabled`). The chart passes it to the config as is. Without the key the
  rendered config does not change and both options stay off.
- CE-16456 (search): control-tasks accepts the optional key `control_tasks.config.crons.search_indexer`
  (`batch_size`, `backfill`). The chart passes it to the config as is. Without the key the rendered config
  does not change and the `searchIndexer` cron does not run.
- CE-16413 (Redis load): a Redis of its own for the bus (API, REALTIME, ASYNC_TASKS, ASYNC_TASKS_CANCEL).
  - realtime takes `redisPubSub` from `host_PubSub` / `port_PubSub` (it used `host` / `port`, unlike server);
    control-tasks and ctrl-sim-api get a `redisPubSub` section from the same keys. They share one connection
    when it is the same host:port as `redis`, so the defaults (`host_PubSub` = `host`) change nothing.
  - Order: first roll out the images that read `redisPubSub` (control-realtime — before them it listened on
    `redis` only —, control-tasks, sim-api), then point `host_PubSub` at another Redis. A separate bus Redis
    is reported by control-tasks `/ready` and sim-api readiness, not required.
  - The bus password is `password_PubSub` when that is set, or with an existing secret and
    `global.redis.secret.usePasswordPubSub: true`; otherwise `password`, as before.
  - `global.redis.cluster.pubsub: false` moves the bus off the Redis Cluster to the standalone `host_PubSub`
    (default `true`: on the cluster, as before).
  - Older images ignore the key and keep the bus on `redis`, which is only right while `host_PubSub` = `host`.
  - control-tasks: images with `/live` may set `appLivenessHttpPath: "/live"` so a Redis restart does not restart
    the pods; the default stays `/ready` for older images.
- ctrl-sim-api: `graphInstallerUrl` in sim-api's config — `config.graphInstallerUrl`, else `https://<global.control.graphInstallerDomain>`
  (pong-server's). sim-api reads the AI long tasks' templates from it; without it a kind with templates turned the
  long tasks off ("templates need graphInstallerUrl").

### New Features

#### 1. Graphs & Actors in new Simulator UI 2.0
- Added **Mind Map** with actor-based topics, nested branches, automatic layout, and inherited branch colors.
- Added **Gantt View** to plan graph actors on a timeline with dependencies, progress and overdue indicators.
- Added **Calendar View** with month, week and day layouts, drag-and-drop scheduling, and event duration adjustments.
- Added **Table View** with actor details, balances, sorting, filtering and CSV/XLSX export.
- Added **Layers 3D** to explore graph layers, shared actors and cross-layer connections in one scene.
- Added **Transaction Heatmap** and layer transaction browsing, with activity measures, account filters and a selected time period.
- Added **Layer Filters and Timeline** with attribute histograms, date ranges, and 2D playback of actor and link presence.
- Added **Arrange by Groups** to organize actors by template, status or field, with previews and undo.
- Added **Branch collapsing** with manual controls, template, field, and balance conditions, configurable child limits, and expandable groups of hidden actors.
- Added **Graph Hole Deadlines** with start and end dates, deadline indicators and overdue highlighting.
- Added **Graph Hole panels** for actor and link holes, with conditions, progress, deadlines, closure status, and close/reopen actions.
- Added **Layer Statistics** showing actors, links, open holes and completion percentages, with live updates and responsive display.
- Added **PNG export** for saving an entire graph layer as an image.
- Added **graph archive export** with a contents preview and control over including actors linked outside the graph.
- Added **actor PDF export** with form data, descriptions and comment history.

#### 2. AI & Automation
- Added a **Simulator MCP Server** for authorized AI-agent access to Simulator tools.
- Added **AI Assistant access from the main menu**, available across application sections.
- Added a **custom Skills picker** for AI prompts in reactions and the AI Console.
- Added **AI Console API** to open the console on a specific page and retrieve its conversation event ID.
- Added **AI Jobs** for background tasks with plans, progress tracking, budget limits and cancellation.
- Added **custom AI buttons** to launch reusable instructions with the current graph, layer, and selected actors as context.
- Added **AI trigger management** for accounts and fields, including configuration, bindings, execution history, retries, and completion.

#### 3. Accounts & Transactions in new Simulator UI 2.0
- Added **Form Field Accounts** to display actor fields and their current values in the Accounts tab.
- Added **Form Field Transactions** to change field values with comments and a dedicated transaction view.
- Added **Form Field Transfers** to move values between actor fields in a single operation.
- Added **Form Field History** with template and field filters for transactions and transfers.
- Added **Actor Ownership Transfer** from actor details or the transfer dialog, with a recorded ownership change.
- Added **System → Coordinates** to view an actor’s graph placements, cell coordinates and dates.
- Added **System → Valency** to browse parent and child actors by form and manage their hierarchical connections.
- Added **Transfer details on graph links** to review all transfers between the connected actors.
- Added **Actor Role Accounts** to track viewers, signers and executors, pending participants and related transactions.

#### 4. Smart Forms & Widgets
- Added **Separate display names** for full operator names in the workspace and shortened names in the customer Widget.
- Added a **Widget setting to hide the chat close button** for individual workspaces or Widgets.
- Added **PostHog integration** for Smart Forms, with analytics events, page tracking and configurable privacy settings.
- Added **Onfido integration** for identity verification in Smart Forms.
- Added **Amazon Connect integration** with an embedded Contact Control Panel in Smart Forms.
- Added **Google Analytics 4 integration** for Smart Form analytics.
- Added **Smart Form Resources** to manage required Account Templates, actors, graphs, nested Smart Forms, and Corezoid projects.
- Added **Smart Form release archives** to install or update forms across workspaces and recreate missing resources.

#### 5. Events & Planning
- Added **access requests from shared links** for actors, events, and meetings, with automatic navigation after approval.

#### 6. Meetings & Collaboration in new Simulator UI 2.0
- Added **Hidden messages in the new interface** for internal notes, with restricted visibility and automatically hidden replies.
- Added **Push-to-talk** by holding Space during meetings and muting again when the key is released.
- Added **Simultaneous screen sharing**, displaying multiple presentations together with individual pinning and preserved zoom.
- Added **Muted microphone warnings** with a one-click Unmute action when speech is detected during a meeting.
- Added **Group chat creation**, group renaming and the ability to add chats to Streams.
- Added **Focused meeting cards on graphs** to display individual participants without interrupting an existing call.
- Added an **Agenda tab** with Invite, Ring, and Start controls, plus one-step access granting and speaker assignment.

#### 7. API & Integrations
- Added a **Dashboard API** to retrieve calculated metrics by dashboard actor and reporting period.
- Added **Pinned message API methods** to list, pin, and unpin chat messages through JSON-RPC.

#### 8. Mobile App
- Added **Mobile deep links across both interfaces** for events, chats, meetings, Smart Forms, and public links, with post-login navigation and browser fallback. Requires the updated mobile app.

### Improvements

#### 1. Performance & Reliability
- Improved **counter storage efficiency** with controlled cleanup of obsolete zero-value records.
- Improved **deployment reliability** with managed PostgreSQL and ScyllaDB migrations for sim-api.
- Improved **actor deletion performance**, reducing database work when cleaning up actors and their related records.
- Improved **graph loading performance** by reducing actor data transfers and loading graph elements in parallel.
- Improved **stream counters, search, calendars and grouped dashboards** with reduced database load and more efficient request handling.
- Improved **service health monitoring** with background dependency checks that reduce repeated database and cache requests.
- Improved **transaction lookup by reference** by reducing unnecessary database searches.
- Improved **actor creation and retrieval performance** by reducing repeated cache requests and separating real-time message handling.
- Improved **cache efficiency** by reducing traffic and unnecessary background processing under heavy load.
- Improved **GitLab graph backups** by committing changed files only and batching access checks.
- Added optional **cache reads from replicas**, with fallback to the primary server when required.
- Improved **bulk permission updates** by batching background statistics and preventing slow statistics requests from blocking access changes.
- Improved **session processing** by reading only the workspace data required for each request.
- Improved **API monitoring** for Smart Forms, Corezoid calls, balance-sorted reads, and stream counters.

#### 2. Graphs & Actors
- Improved **graph settings** with separate layer settings and personal preferences, inline controls and reset options.
- Improved **graph labels** when zooming out and proportional scaling of actor names, balances, hole indicators, and link labels when zooming in.
- Improved **actor images** by using the Account Template image when an actor has no image of its own.
- Improved **actor details** with distinct nested-actor cards, collapsible form sections, compact field labels, and description tooltips.
- Improved **nested layer layout**, automatically expanding parent frames to accommodate deeper layers without clipping their contents.
- Improved **graph view switching** by placing Graph 3D alongside other views and preserving the selected view in the URL.
- Improved **actor previews** on hover to include form data in descriptions, comments and form labels.
- Improved **actor renaming** with direct title editing in both 2D and 3D graph views in new Simulator UI 2.0.
- Improved **actor page layout** with a collapsible context panel and a keyboard shortcut to show or hide it.
- Improved **actor field readability** with formatted JSON blocks, full-value copying and expandable long text.
- Added **rotation controls for images and text notes**, including angle snapping, 90-degree rotation and reset.
- Improved **graph connections** with automatic canvas scrolling and reliable actor linking at any zoom level.
- Improved **selection highlighting** to emphasize connected actors and links while dimming the rest of the layer.
- Improved **graph radar identification** with an updated toolbar icon.

#### 3. AI & Automation
- Improved **AI Console input and layout** with a resizable sidebar, a clearer prompt editor, and support for longer prompts.
- Improved **AI request handling** with clear queue status and suppression of file digests in closed conversations.
- Improved **account creation through AI and MCP** with tags and account folders applied in the same operation.

#### 4. Accounts & Transactions
- Improved **transaction and transfer row actions** with Repeat, Corrective and copying of links, IDs and references.
- Improved **historical balance reconciliation** with manual checks, scheduled sampling and configurable recovery of missing counter records.
- Improved **Accounts on the Graph** with individual removal, Clear all, currency labels and readable long account names.
- Improved **numeric account management** with creation, editing, removal, balance limits, search visibility, and inherited or individual account permissions.

#### 5. Description Editor & Attachments
- Improved **editing performance in large Markdown blocks** by reducing work on unchanged content.
- Improved **image viewing** with zoom and panning in chat and attachment previews.
- Improved **Markdown file previews** to display images referenced from event attachments.
- Improved **Markdown tables** with visual editing, table insertion and row and column controls.
- Added **description quoting** in comments, with navigation between quoted fragments and their associated reactions.
- Improved **file upload feedback** with upload status indicators and warnings before leaving a page with uploads in progress.

#### 6. Events & Planning
- Improved **event activity previews** so viewing an event no longer replaces its latest meaningful reaction.
- Improved **event links** with Copy link, Open in new tab, and native browser actions using context menus, modifier keys, or middle-click.
- Improved **Sign, E-Sign, and Done controls** with consistent icons, action chips, and status updates without reloading.

#### 7. Meetings & Collaboration
- Improved **call transcripts** with distinct presentation and separate counts for voice and chat messages.
- Improved **meeting picture-in-picture** to open in chat mode without subtitles overlapping shared content.
- Improved **meeting notifications** to announce new participants while a call is in the background and provide a return action.
- Improved **chat message layout** by placing timestamps at the end of the last text line where space allows.
- Added **per-participant meeting sound settings** to control reminder and ringing sounds for scheduled meetings.
- Added **file attachments in call transcripts** through clipboard paste, drag and drop, or the file picker.
- Improved **meeting reactions** with a searchable emoji picker, recent emoji, sender names, and rate limits.
- Added **Hide from stage** and **Show on stage** controls for other participants’ screen shares in your own meeting view.
- Improved **Join and Accept notifications** to open calls in a new tab while preserving the current workspace page.

#### 8. Navigation & Notifications
- Improved **long lists** with consistent Show more and Show less controls.
- Improved **main navigation** with pinning, automatic hiding and a choice of bottom or left placement.
- Improved **Stream and Filter tabs** with persistent drag-and-drop ordering and actor colors adapted to light and dark themes.
- Improved **reaction notifications** with author avatars and direct navigation to the relevant comment or reply.
- Improved the **Notification Center** so popup notifications also appear in the notification history across supported interfaces.
- Improved **identifier copying** with Form ID and Form Actor ID chips, compact system-account controls, and contextual tooltips.
- Improved **runtime navigation** with native browser actions for opening sections in new tabs and a direct Simulator.Account link.
- Improved **runtime error pages** with clearer recovery actions for connection, navigation and access errors.
- Improved **notification grouping** with counters for repeated notifications and a collapsible list that preserves distinct messages.

#### 9. Smart Forms & Widgets
- Improved **legacy Smart Form loading** with a visible progress indicator and a readable presentation in every interface theme.

#### 10. API & Integrations
- Improved **API initialization** with automatic registration of required scopes and permissions.
- Improved **graph-layer API pagination** with cursors to prevent skipped or duplicate records when layers change during retrieval.

#### 11. Access Control & Security
- Improved **session expiry handling** by redirecting users directly to sign-in.
- Improved **API abuse protection** with configurable rate limits and progressive restrictions for authenticated users and API keys.
- Improved **workspace membership updates** with user and API-key types and active, blocked or deleted statuses.
- Added **Group Details** to inspect group members, API keys, permissions and reaction statistics from access lists.
- Improved **account-service communication security** by routing server-side requests, including graph installation, through internal service addresses.
- Improved **participant access lists** with profile previews on hover and direct navigation to user actors.
- Improved **cascade sharing** with API previews of affected permissions and one summary notification per owner.
- Added optional **allowed-domain filtering for images** to restrict server-side image loading.
- Improved **dependency security** with updates addressing high- and critical-severity findings.

### Bug Fixes

#### 1. Graphs & Actors
- Fixed **actor reference fields** displaying plain text instead of links to related actors.
- Fixed **legacy graph images** missing from the new editor, with placeholders for unavailable images.
- Fixed errors when **changing an existing actor’s template** in the new interface.
- Fixed **Open the link panel** to display editable link details, endpoints and attached link actors.
- Fixed **Time Coordinates** labels and date values being clipped in actor side panels.
- Fixed **image actors** rendering as circles and failing to open their actor panels from the canvas.
- Fixed **actor side panels** remaining open after the actor is removed from the graph layer.
- Fixed **missing hierarchy links** when creating or updating actors through actor-reference form fields.
- Fixed **nested graph navigation** opening the actor’s relationship graph instead of its internal graph structure.
- Fixed **graph link placement** when source or target placement identifiers were missing.
- Fixed **graph radar sizing** when the radar expanded across the screen.
- Fixed incorrect **Arrange by Groups totals** for actors that remain in place.
- Fixed **layer and dashboard actor-card actions**, restoring layer removal from graphs and dashboard sharing.

#### 2. Accounts & Transactions
- Fixed **field history** so Integer and Float values display correctly and changes involving zero are recorded.
- Fixed **historical account balances** omitting transactions or assigning backdated entries to the wrong date.
- Fixed **transaction history scrolling and transfer navigation**, restoring access to full transfer details and the account transaction list.
- Fixed **Repeat transfer** not prefilling values for form-field transfers.
- Fixed **graph imports and duplication** creating actors without their system accounts and related counters.
- Fixed **missing graph balances after re-adding a cleared account and currency pair**.
- Fixed **transaction counters** including declined operations, limit markers, and recalculations; added tools to rebuild historical counts.
- Fixed **date-range interpretation** when Unix timestamps in seconds were used for balances, history, reactions, and charts.

#### 3. Smart Forms & Widgets
- Fixed **Smart Form navigation** retaining stale query parameters, dropping URL fragments, and failing in embedded, header, or modal views.
- Fixed the **Account Template editor** remaining open after saved changes.
- Fixed **stale Smart Form styles and image references** after releases, editor changes or updates to application files.
- Fixed **Multiselect chips** preventing users from selecting and copying their text.
- Fixed **missing user login and profile data** passed to legacy Smart Forms in the new interface.
- Fixed **Smart Form language selection** ignoring languages configured in the form.
- Fixed **Widget attachment batches** failing entirely when one uploaded file was rejected.

#### 4. Dashboards & Filters
- Fixed **Pie, Line, and Stacked Bar totals** after hiding or restoring legend entries, including totals returned by the Dashboard API.
- Fixed **missing dashboard periods** when the selected date range crosses a daylight-saving time change.
- Fixed **dashboard editing** being blocked when the source configuration was empty.
- Fixed **dashboard transaction counts** incorrectly displaying zero.
- Fixed **keyboard entry of dates and times** in Actors Bag filter conditions.
- Fixed **Account Template search** for names containing multiple words.
- Fixed **long template names** expanding Actors Bag rows instead of being truncated.
- Fixed **Actor Filters creation** opening the general actor dialog instead of the filter dialog.

#### 5. Events & Planning
- Fixed **blocked API keys in Gantt assignments** and missing Unavailable labels for blocked or deleted assignees.
- Fixed **event tab links** so reloads and shared URLs restore the selected tab without unintended meeting re-entry.
- Fixed **Event and User mentions** that did not open event cards or show user previews.
- Fixed **electronic signing after Sign** becoming unavailable when the actor switched to read-only.
- Fixed **long event field content overflowing actor cards**.
- Fixed **Events actor creation in Calendar View** and validation of optional end dates and date ranges.
- Fixed **outdated event dates in actor panels** after dragging events in the calendar.
- Fixed **Approve and Execute actions** in actor panels and overlapping borders on workflow reactions.
- Fixed **event tag lists and loading indicators extending outside their popup**.

#### 6. Meetings & Collaboration
- Fixed **duplicate and looping messages** when scrolling through chat history.
- Fixed **hidden-message controls and state** with clearer indicators and preservation of each chat’s selected mode.
- Fixed **comment history loading** for large discussions, deleted parent messages, and pagination of earlier comments.
- Fixed **leaving SIP calls** when a participant had already left or the room had closed.
- Fixed **microphone device names** being clipped in the meeting audio menu.
- Fixed **call summaries in newly created direct chats** incorrectly appearing in the chat creator’s To Do list.
- Fixed **clipped chat headers and right-side panels** when opening a conversation.
- Fixed **Picture-in-Picture reopening after dismissal** when switching browser tabs during a call.
- Fixed **speaker assignment** for users who access an event through a shared group.
- Fixed **incoming call notifications on iOS**.

#### 7. Description Editor & Attachments
- Fixed **copy-paste formatting from Apple Notes** in Firefox on macOS.
- Fixed **Markdown block selection** so lists, quotes and code apply consistently without including an unselected following paragraph.
- Fixed **mixed inline formatting** adding spaces inside words when Markdown was saved.
- Fixed **comment attachment previews**, including image thumbnails, Markdown files and clipped filenames.
- Fixed **SVG rendering and download file types** for SVG, CSV and JSON attachments.
- Fixed **HEIC/HEIF uploads** being rejected and added clear preview placeholders where browser image support is unavailable.
- Fixed **Office document uploads** being rejected as ZIP archives when DOCX, XLSX or PPTX files were allowed.
- Fixed **attachment and meeting-recording downloads**, preserving original or renamed filenames and handling download and preview links consistently.
- Fixed **event file uploads and archive downloads** failing with storage and archive-preparation errors.
- Fixed **large attachment downloads** failing silently or not completing.
- Fixed **HTML formatting** breaking after an unmatched Markdown opening tag in descriptions.
- Fixed **text color changes affecting unselected content** in event chat messages.
- Fixed **file renaming** accepting empty or whitespace-only names.

#### 8. AI & Automation
- Fixed **Corezoid process creation and updates from AI Console** failing because of connection timeouts.
- Fixed **actor avatar updates through AI Console** and refreshed their display in actor cards and legacy graphs.

#### 9. Mobile App
- Fixed **event Chat navigation** unexpectedly triggering sign-in again in the mobile application interface.
- Fixed **account deletion errors** not being shown in the mobile application.
- Fixed **iOS Universal Links** opening supported Simulator links in the browser instead of the application.

#### 10. Navigation & Notifications
- Fixed **email notifications** not being sent for events, access changes and reactions in the new backend.
- Fixed **updates and notifications for large groups** not reaching members beyond the first 100 users.
- Fixed **briefly unthemed dialogs, dropdowns and notifications** during runtime initialization and theme changes.
- Fixed **copy-button tooltips** appearing away from the corresponding identifier.

#### 11. API & Integrations
- Fixed **Corezoid webhook delivery** and **vector search availability** in the new backend.
- Fixed **API-key identity in events** being reported as a regular user when no webhook was configured.
- Fixed **actor-filter validation and examples**, returning clear errors for invalid calendar-filter JSON.
- Fixed **unknown REST routes** returning the wrong HTTP error status.

#### 12. Access Control & Security
- Fixed **sensitive-data logging** in account service error handling.
- Fixed **reaction counts** to respect hidden-comment permissions and refresh correctly when comment visibility changes.
- Fixed **user and group selection** retaining search text after selection and losing selected group names.
- Fixed **security issues in embedded messaging, legacy sign-in and configuration access**.
- Fixed **access remaining active** after user blocking, permission revocation, or webhook removal, including blocked users’ existing real-time connections.
- Fixed **access-level labels** showing Viewer when a user has higher effective permissions.
- Fixed **server-side URL validation** issues affecting proxy and metadata requests.
- Fixed **Safari and iOS sign-in** returning to an error page before the login form could open.

#### 13. Performance & Reliability
- Fixed **lost or stale changes** after saving actors, templates, comments, attachments and other data through sim-api.
- Fixed **workspace initialization errors** affecting system actors and real-time messages after a fresh installation.
- Fixed **database transactions remaining open after service startup**, preventing unnecessary connection retention.

## [0.3.83] - 2026-12-03
### Helm changes

- ctrl-ai-hermes 0.2.0: the AI long-task Hermes pods (CE-16314, sim-api `ai.long`) next to the AI Console's
  `sim-ai-hermes`, under `global.control.ctrl_ai_hermes.long` (off by default; renders only with
  `ctrl_ai_hermes.enabled`). Each `long.instances.<name>` (default `sim-ai-hermes-long` — profile `extraction`,
  dashboard on — and `sim-ai-hermes-long-est` — `extraction-estimation`) is its own StatefulSet (1 pod, PVC
  `state-<name>-0`), Services `<name>` / `<name>-headless` (8642, 8643, 9119 with the dashboard), NetworkPolicy and,
  with `dashboard.host`, Ingress `<name>-dashboard` (`private-nginx`). The profile comes from the
  `long-hermes-profiles:<long.profiles.tag>` image (init container → `/opt/long-profile`); a new tag rolls the pods.
  One Secret `sim-ai-hermes-long-env`, optionally an ExternalSecret whose keys may each come from their own remote
  secret (`externalSecret.data`). The console's objects render byte-identically (README).
- ctrl-ai-hermes: the console's env loop, placement, egress rules and ExternalSecret are named templates shared with
  the long instances; its ExternalSecret also takes `secret.externalSecret.data` (per-key remote secrets).

## [0.3.82] - 2026-12-03
### Helm changes

- ctrl-sim-api: own Postgres settings under `global.control.ctrl_sim_api.config.postgres` — `maxOpenConns` /
  `maxIdleConns` (per pool) and `replica.enabled` / `host` / `port`: a read replica for sim-api ONLY. The global
  `global.db.secret.slave` switch also moves server and control-tasks to the replica; with it unchanged (and nothing
  set) the render is byte-identical. The replica is reached directly, not through pgbouncer — cap it with
  `maxOpenConns`.

## [0.3.81] - 2026-11-11
### Helm changes

- Applications versions:
  - server - 5.190.0
  - frontend - 5.190.0
  - realtime - 3.19.0
  - control-tasks - 2.93.0
  - widget - v1.109.0
  - claude-code-api - 1.18.0
  - ctrl-sim-api - 0.16.0
  - ctrl-ai-hermes - 0.16.0
  - ufs - 1.2.0
  - sim-vector - 1.3.2
  - mf-api - 1.0.6
- ctrl-sim-api: `corezoid.processes` (`sendEmail`, `accRegistrations`) is rendered into sim-api's config from
  `global.control.corezoid.processes`, as charts/server already does for pong-server. Without it sim-api dropped every
  notification e-mail (access grants, owner notices, reactions — prod log «directUrl is not configured, mail dropped»)
  and its registration system events. Values without `processes` render as before.
- Marketplace options, all opt-in — the stock render is byte-identical:
  - `global.control.initResources`: `resources` for every init container and the `postgres-post-install` hook Pod.
  - `global.control.existingSecret`: apiSecret, superAdminApiKey, `auth.key` and the app DB password from a
    pre-created Secret via `secretKeyRef`; the ConfigMaps then carry only `${...}` placeholders (README).
  - Optional PDB per component (`<component>.pdb.enabled`) and `autoscaling/v2` HPAs for widget, ctrl-sim-api
    and control-tasks (`autoscaling.createHPA` + `autoscaling.enabled`).
  - `values.yaml`: removed the duplicated `autoscaling:` blocks of frontend, realtime, server, widget and
    control_tasks (YAML kept the last one; the surviving blocks are unchanged).
  - `Chart.yaml` declares the vendored redis, redis-control, postgres, pgbouncer, scylladb and nfs-provisioner
    subcharts, so `helm lint` passes. CI drops the three of them it excludes from the package.
- control-tasks: optional cron `scylla_calc_amount_cleaner` (CE-16183) — deletes the zero `scylla_calculated_amount`
  rows of counter accounts and orphans in ScyllaDB `counters`. Rendered into `crons` only when
  `global.control.control_tasks.config.crons.scylla_calc_amount_cleaner` is set, passed through as is:
  `{mode: dry_run|delete|off, workers_count, deletes_per_sec}`. Needs control-tasks with the cron (develop after CE-16183);
  older images ignore the key. Runbook: control-tasks `docs/scylla-calc-amount-cleanup.md`.
- ctrl-ai-hermes: `replicas` > 1 renders only when `ctrl_sim_api.config.ai.hermes.shards` lists at least as many pods
  (or with `shardsConfiguredInSimApi: true` when sim-api's `config.ai` is kept elsewhere). The container drops all capabilities, forbids privilege escalation and uses the
  `RuntimeDefault` seccomp profile (`securityContext` / `podSecurityContext`, still root).
- ctrl-ai-hermes (Simulator AI / AI Console agent runtime, Hermes): new optional sub-chart (`charts/ctrl-ai-hermes`,
  condition `global.control.ctrl_ai_hermes.enabled`, disabled by default). StatefulSet `sim-ai-hermes` (one state
  volume per pod, `persistence.storageClassName` must be block storage — not EFS/NFS), Services `sim-ai-hermes` and
  `sim-ai-hermes-headless` (one DNS name per shard), its own NetworkPolicy (ingress only from ctrl-sim-api and the
  metrics namespace), ServiceMonitor, optional ExternalSecret. Image `<repotype>/ctrl-ai-hermes:<tag>`, the tag set by
  sim-api CI through pong/control-deploy (`APP_NAME=ctrl_ai_hermes`). The names are those of the stands' former raw
  manifests, so an existing `sim-ai-hermes` StatefulSet and its PVC `state-sim-ai-hermes-0` are taken over as they are
  (`charts/ctrl-ai-hermes/README.md`).
- pgbouncer-control: `reserve_pool_size` is configurable through `global.db.reserve_pool_size` (default `"400"`,
  unchanged). Lets an install cap the extra server connections per pgbouncer pod.

### Improvements / New Features

#### 1. New Features
- **AI Console** — Deployed the AI Console infrastructure across development, pre-production, and production environments.
- **System Forms Access Management** — Enabled workspace owners and administrators to grant API keys View or Edit access to all existing and future actors of a system form.
- **Grouped Option Lists** — Added expandable groups with improved search, keyboard navigation, and incremental loading for mentions and option selection.

#### 2. Improvements
- **Widget Accessibility** — Improved keyboard navigation, screen reader compatibility, button announcements, dropdown accessibility, and text-to-speech behavior.
- **File Upload Metadata** — Extended the Universal File Storage service to capture uploader information, upload sources, and target actors or events.
- **Rich Text Rendering** — Added support for basic HTML formatting, including links, lists, and styled text, in reactions and actor descriptions.
- **Seamless Application Updates** — Improved deployment handling to apply new application versions during navigation without interrupting active calls or displaying unnecessary update dialogs.
- **Mobile Application Stability** — Completed validation of iOS and Android version 1.0.45, including microphone controls, call termination, and reconnection scenarios.

#### 3. Performance & Stability
- **Actor Creation Performance** — Optimized actor creation to reduce unnecessary database writes and improve processing efficiency.
- **Background Task Processing** — Introduced separate processing queues and concurrency limits for resource-intensive operations, including access management, graph cloning, and imports/exports.
- **API Reliability** — Improved database connection handling, error responses, and recovery from temporary connection failures.
- **Monitoring & Observability** — Enhanced Grafana dashboards for Simulator API and AI Console with persistent configuration and additional operational metrics.
- **Event Delivery** — Extended OAuth client notification subscriptions to support multiple endpoints, improving event delivery across platform services.

### Bug Fixes

#### 1. Actors & Forms
- **Linked Actors** — Fixed an issue where newly linked actors did not appear in their corresponding form groups until the page was refreshed.
- **Actor Filters** — Fixed errors when selecting the Notes form in actor filters.
- **Currency Creation** — Fixed an API error that occurred when creating a new currency.

#### 2. Events
- **Event Comments** — Fixed text loss when dragging and dropping images into comments.
- **Event Descriptions** — Fixed incorrect saving of descriptions after inserting empty lines.
- **Event Calendar** — Fixed overlapping toolbar elements when displaying the calendar alongside an event panel.
- **Recurring Events** — Fixed incorrect event times following daylight saving time transitions.
- **Event Editing** — Resolved incorrect access-denied errors when editing events.
- **SVG Images** — Fixed incorrect rendering of uploaded SVG images in event descriptions.

#### 3. Notifications & Meetings
- **Notifications** — Fixed disappearing read notifications and restored the ability to clear all notifications regardless of their read status.
- **Meeting Transcription** — Fixed an issue where transcripts were unavailable to some participants who joined or refreshed an active meeting.

#### 4. Widget
- **Widget Menus** — Fixed accumulated event handlers in menus and popups to prevent performance degradation during extended sessions.

## [0.3.80] - 2026-11-04
### Helm changes

- Applications versions:
  - server - 5.189.0
  - frontend - 5.189.1
  - realtime - 3.18.1
  - control-tasks - 2.92.0
  - widget - v1.108.0
  - claude-code-api - 1.17.0
  - ctrl-sim-api - 0.15.11
  - ufs - 1.1.0
  - sim-vector - 1.3.1
  - mf-api - 1.0.6
- mf-api (Migration Factory API): new optional sub-chart (`charts/mf-api`, condition `global.control.mf-api.enabled`,
  disabled by default), published by `ingress-mf-api.yaml` on `global.control.mf-api.mfApiDomain`.
  New optional value `global.control.mf-api.hostAliases` — rendered as the pod's `hostAliases`, so a callback host
  that the cluster's DNS resolves to a private address can be pinned to its public one.
- ctrl-sim-api: `global.control.webConfig.digitalSignature` (`scriptUrl`, `allowedProviders`) is now rendered into
  the sim-api `webConfig` too, so sim-api sees the e-signature widget the server already gets.
- ctrl-sim-api: new optional values under `global.control.ctrl_sim_api.config`, rendered as is; not set — config unchanged:
  - `ai` — AI Console: agent runtime, Hermes server, budget, router.
  - `webhooks`, `vectorizer` — workspace webhooks and the vectorizer.
  - `saNotify` — rendered as `sa.notify`; sim-api registers itself as the account notify URL.
  - `peers` — trusted installations for remote smart form deploy.
  - `authReturnUrls` — origins of web clients outside `trackUrl` allowed to receive the OAuth code.
- sim-vector: new optional `global.control.sim_vector.embedding` — embedding provider (`tei`, `apigw`, `hybrid`),
  API Gateway URL and token, batch size, timeouts, sync/async API Gateway mode with callback URL.
  Rendering fails for `apigw`/`hybrid` without a URL and for async mode without `apigw` or a callback URL.
- realtime: new optional value `global.control.realtime.config.ws` — rendered as the `ws:` section of `control_realtime.yml`
  (`ping_interval_sec`, `pong_timeout_sec`, `queue_size`, `overflow`, `resync_limit_per_min`). Not set — config unchanged.
- sim-tei: optional `global.control.simTei.podAnnotations`, `config.maxBatchTokens`, `extraEnv` and `startupProbe` / `readinessProbe` /
  `livenessProbe` (off by default).
- ingress: `Control-Client` added to `cors-allow-headers` — control-widget sends it on every API request,
  and its cross-origin preflight failed without it.

### Improvements / New Features

#### 1. Graphs & AI
- Added Graph Simulation action to launch scenario simulations through Simulator MCP directly from the Graph toolbar.
- Added Add Source action to submit files, text, or links for graph enrichment through AI agent.

#### 2. Events & Planning
- Added Gantt Assignee Management with direct assignee selection, avatars, and support for workspace API keys.

#### 3. Meetings & Collaboration
- Added Scheduled Meeting Reminders five minutes before meetings and at their start.

#### 4. Performance & Reliability
- Improved counter storage performance, reducing unnecessary ScyllaDB resource consumption.
- Improved real-time chart updates without recreating charts or resetting legends, axes, and selected series.
- Improved real-time updates for events and chats, including recovery after WebSocket reconnection and inactive browser sessions.
- Improved realtime connection handling to prevent lost updates during client queue overflow.
- Improved production deployment reliability and on-premises infrastructure configuration.

#### 5. Graph & UI/UX
- Improved graph navigation and presentation with consistent handling of layers, actors, and embedded graph views.
- Improved transaction navigation from account histories and chart drill-downs, preserving filters and list positions.
- Added confirmation warnings for Graph Hole Rollback and Reopen operations.
- Improved mention navigation across descriptions, comments, and forms.
- Improved @mention suggestions with actor avatars and consistent visual presentation.

#### 6. Description Editor
- Introduced a unified Markdown rendering engine for consistent content editing and display.
- Improved Markdown compatibility, including nested lists, tables, code blocks, and rich-text formatting.
- Improved copy-paste formatting from Google Docs, Microsoft Word, Apple Notes, and Notion.
- Improved image handling in descriptions, including pasting images alongside formatted text.
- Improved rich-text list editing with indentation, numbering, keyboard shortcuts, and undo behavior.
- Improved Markdown image rendering in both new and legacy interfaces.
- Improved line-break handling in emails, push notifications, feeds, change history, descriptions, and graph exports.

#### 7. Events & Integrations
- Improved embedded Events List integration with external refresh commands and event selection callbacks.
- Improved event synchronization when returning to inactive browser tabs or reconnecting to the server.
- Improved file-upload callbacks with uploader identity and upload source information for antivirus integrations.
- Removed technical viewed service events from user-visible chat histories.

#### 8. Dashboards & Filters
- Improved Top-N dashboard validation with clear errors for invalid or inaccessible account filters.
- Improved Actor Filter compatibility between the new Simulator interface and legacy backend.
- Improved dashboard configuration safeguards for Simulator MCP operations.

#### 9. Access Control & Security
- Improved workspace owner permission protection to prevent accidental revocation of essential access rights.
- Strengthened anonymous session security with workspace membership and access validation.
- Improved API-key and system-form access handling in Simulator MCP.
- Improved image and proxy endpoint security with safer content validation.
- Improved text-to-speech integration security by routing requests through an authenticated backend endpoint.

#### 10. Meetings & Media
- Improved noise cancellation handling by enabling it automatically without requiring manual configuration.

### Bug Fixes

#### 1. Graphs & Actors
- Fixed errors when creating actor connections that already exist.
- Fixed incorrect handling of saved Actor Filters and their conditions.
- Fixed Actor Filters failing to save due to invalid backend operation combinations.
- Fixed inconsistent access restrictions for system-form actors.

#### 2. Accounts & Transactions
- Fixed dashboard account selection displaying accounts outside the selected actor.
- Fixed incorrect placeholder and helper text rendering in Account Formula Builder.
- Fixed navigation inconsistencies when opening transactions from account histories.

#### 3. Smart Forms & Widgets
- Fixed Smart Form Button autoSubmit ignoring dynamically configured interval and maximum execution count values.
- Fixed Select and Multiselect controls becoming unresponsive after selecting values.
- Fixed single-value Actor, User, and Account selectors stopping after item selection.
- Fixed 403 Access Denied errors during authorized anonymous file uploads in public Smart Forms.
- Fixed missing source_upload events after multiple file uploads.
- Fixed cleared Smart Form configuration fields not being removed after saving.
- Fixed widget welcome forms failing to recognize required dropdown selections.
- Fixed Tab and Shift+Tab navigation inside Smart Forms unexpectedly switching between events.
- Fixed keyboard focus loss in searchable popup selectors.

#### 4. Dashboards & Charts
- Fixed real-time chart flickering and unexpected visual resets.
- Fixed dashboard sources temporarily displaying "Untitled source".
- Fixed dashboards created through Simulator MCP containing incompatible source configurations.
- Fixed invalid or duplicate account entries in dashboard configurations.

#### 5. Events & Calls
- Fixed Events Owner filtering not applying the selected user or assigned operator.
- Fixed event lists retaining outdated data after WebSocket reconnection.
- Fixed embedded event lists failing to refresh after external changes.
- Fixed missing error notifications when image uploads to event descriptions failed.
- Fixed Test Microphone not playing back recorded audio in Media Settings.

#### 6. Description Editor & UI
- Fixed incorrect Markdown and BBCode rendering in descriptions.
- Fixed nested Markdown lists losing indentation and numbering in exported PDFs.
- Fixed image resizing, visibility, and clipboard insertion issues in the Description Editor.
- Fixed images with custom dimensions not displaying correctly in notification emails.
- Fixed incorrectly rendered mention chips in comments.
- Fixed mention popups opening away from the cursor.
- Fixed unwanted quote insertion when selecting text in widgets.
- Fixed modal windows unexpectedly closing after text selection.
- Fixed long actor names overlapping action buttons.
- Fixed excessive spacing between Markdown list items.
- Fixed incorrectly displayed tags in Calendar event descriptions and exported PDFs.

## [0.3.79] - 2026-11-10
### Helm changes

- SIM API Grafana dashboard (`mixins/dashboards/sim-api.json`): new collapsed row «API anti-spam (CE-16182)» — the anti-spam admission gate and bans (empty until a sim-api with CE-16182 runs with `apiAbuse.mode` on); the standalone `mixins/dashboards/api-abuse.json` (ConfigMap `api-abuse-dashboard`) is removed.
- AI Console Grafana dashboard (`mixins/dashboards/ai-console.json`, ConfigMap `ai-console-dashboard`, folder Control): the sim-api `docs/grafana/ai-console-dashboard.json` version (9 rows, 62 panels: usage, problems, speed, dialogs, money, router, Hermes). The SIM API dashboard (`mixins/dashboards/sim-api.json`) gains a link to it.
- SIM API Grafana dashboard (`mixins/dashboards/sim-api.json`) updated to the sim-api `docs/grafana/sim-api-dashboard.json` version (15 rows, 72 panels, incl. "Users (people)").

## [0.3.78] - 2026-10-12
### Helm changes

- Applications versions:
  - server - 5.185.0
  - frontend - 5.185.2
  - realtime - 3.16.0
  - control-tasks - 2.88.0
  - widget - v1.104.1
  - claude-code-api - 1.16.0
  - ctrl-sim-api - 0.12.0
- UFS: values written before 0.3.77 (`global.control.ufs.db.secret`) are honoured again;
  the post-install job creates the `ufs` database only when UFS uses the control app user.
- New optional value `global.redis.volumeName` — the PV name an existing redis PVC is bound to.

### Bug Fixes

#### 1. Fixed dropdown (select) fields in forms: a value chosen with the mouse was not applied, the form change event was not sent and dependent buttons (e.g. Start Chat in the widget welcome form) stayed disabled.

## [0.3.77] - 2026-10-07
### Helm changes

- Applications versions:
  - server - 5.185.0
  - frontend - 5.185.0
  - realtime - 3.16.0
  - control-tasks - 2.88.0
  - widget - v1.104.0
  - claude-code-api - 1.16.0
  - ctrl-sim-api - 0.12.0
- Dependencies:
  - account - 3.31.2 (minimum required Account/SingleSpace version)
- UFS: enabling `global.control.ufs.enabled` is now enough — the chart creates the UFS secret
  and the `ufs` database, using the control DB connection unless `ufs.secret.data` overrides it.
  ClamAV scanning is off by default; enable it together with `global.control.clamav.enabled`.
- New optional values:
  - `global.control.imageProxy` — the control domain is trusted automatically and `allowedHosts`
    only adds exceptions (wildcards `*.example.com` supported); list other hosts that resolve
    to private IPs, e.g. the auth domain.
  - `global.control.systemAccounts.enabled` — automatic system account creation (default `true`;
    set `false` to disable).
  - `global.control.counters.read.maxYearsInBalance` — balance read depth (recommended: 2).
  - `global.control.webConfig.uiDefaults` — UI defaults, e.g. `eventsDndLinking: false`.
- `scylladb.localDataCenter` is now applied to control-tasks and ctrl-sim-api as well.
- Fixes for UFS, frontend attachments volume and imageProxy/claude-code-api settings.
- Upgrade notes:
  - DB migration 5.182.0 drops the legacy `layer_to_actors_position_gis` index (irreversible).
    If `global.control.ctrl_sim_api.tag` is pinned below 0.8.1, remove the pin or bump it
    in the same upgrade.

### Improvements / New Features

#### 1. Graphs & Collaboration
- Added Graph import/export with support for preserving graph metadata and names.
- Added Universal Search across actors, forms, accounts, and users.
- Added Graph and Task access permissions with separate access control for graphs and entities within them.
- Added Workspace Webhooks management with search, creation, editing, and deletion.
- Added Console Custom Functions with context-aware function management and a redesigned toolbar.
- Added MCP tool allow-list configuration for the Simulator.Company AI Console.

#### 2. Events & Planning
- Added automatic parent task progress calculation in Gantt based on child task status.

#### 3. Accessibility
- Added WCAG 2.1 accessibility improvements for the Simulator CDU widget.

#### 4. Performance & Reliability
- Improved performance of account tree and counter operations, reducing unnecessary resource consumption.
- Improved handling of large file uploads to prevent browser crashes.
- Migrated Simulator UI Kit CI to scalable Kubernetes-based GitLab runners with ARM64/AMD64 support.
- Improved real-time updates for counters, actors, and events.

#### 5. Graph & UI/UX
- Improved graph interaction and navigation across actors, accounts, and connections.
- Improved handling of graph layers and phase creation.
- Improved Actor and Account views with better navigation and contextual actions.
- Improved filtering behavior in actor and account lists.
- Improved console custom-bar integration with actors.
- Improved interaction feedback and tooltip behavior in Live Calls.
- Improved session handling for anonymous users after session expiration.

#### 6. Access Control
- Improved permission handling for Graph, Task, Actor, Account, and Trigger entities.
- Improved handling of inaccessible triggers and permission-restricted actions.
- Added configuration to disable automatic system account creation when required.

### Bug Fixes

#### 1. Graphs & Layers
- Fixed automatic graph layout returning a 400 error instead of positioning nodes.
- Fixed actor connections not appearing or updating correctly.
- Fixed incorrect connection rendering and connection replacement behavior.
- Fixed validation and highlighting issues when creating or editing graph connections.
- Fixed phases failing to be added to an Actor Graph Layer because of incorrect occupied-cell coordinates.
- Fixed actors count being incorrect after changing filters.
- Fixed graph UI elements overlapping after icon updates.

#### 2. Accounts & Transactions
- Fixed transfer transactions incorrectly crediting the sender account instead of debiting it.
- Fixed errors when opening or navigating to an Actor Account page.
- Fixed incorrect account data and balances being displayed in certain views.
- Fixed incorrect dashboard values related to account data.
- Fixed transaction submission errors caused by invalid decimal precision.
- Fixed Account and Trigger management permission issues.

#### 3. Dashboards & Charts
- Fixed Stacked Bar dashboards getting stuck on an infinite loader after creation.
- Fixed Top-N chart errors when the filter source does not contain an account.
- Fixed dashboard filtering and data display issues.
- Fixed account dashboard and chart rendering problems.

#### 4. Events & Calls
- Fixed incorrect event sharing images for users with long email addresses.
- Fixed incorrect URLs and text when replying to messages containing event chips.
- Fixed Live Calls layout shifting when screen sharing is enabled or disabled.
- Fixed incorrect tooltip positioning in calls.
- Fixed issues opening calls from shared links.
- Fixed trigger names not being displayed correctly.
- Fixed inaccessible trigger actions incorrectly redirecting users to a 403 page.

#### 5. Description Editor & UI
- Fixed text overlap and content clipping in Actor View.
- Fixed long continuous text and JSON overflowing adjacent UI elements.
- Fixed description content displaying outdated data.
- Fixed text-selection toolbar positioning.
- Fixed image attachment previews incorrectly showing "This file is no longer stored."
- Fixed several Smart Form, Event, Chat, and navigation UI inconsistencies.
- Fixed AI Console conversation rendering issues.
- Fixed search by Form ID.
- Fixed multiple UI stability issues related to dialogs, dropdowns, and navigation.

#### 6. Access, Permissions & Stability
- Fixed incorrect access redirects for users without Actor access.
- Fixed permission checks for deleted or inaccessible entities.
- Fixed repeated API requests when opening the Actor sidebar.
- Fixed trigger management inconsistencies between accessible and inaccessible triggers.
- Fixed multiple permission-related edge cases across Graph, Task, Actor, Account, and Trigger entities.

## [0.3.76] - 2026-09-09
### Helm changes

- Applications versions:
  - server - 5.181.0
  - frontend - 5.181.0
  - realtime - 3.16.0
  - control-tasks - 2.86.0
  - widget - v1.102.0
  - claude-code-api - 1.12.0

### Improvements / New Features

#### 1. Graphs & Graph Editing
- Added Graph import/export through the Simulator API, including preservation of graph metadata and names.
- Added Sequence Diagram view for visualizing graph execution flows.
- Added Hole management improvements, including collapse, conditional closing, and returning to a hole after editing.
- Added support for displaying holes and hole relationships in Gantt view.
- Added Actor and User Entity Pickers for easier selection of entities in forms and graph configuration.
- Added Origin information to the Graphs list.
- Added layer search by ID when adding layers to a graph.
- Added improved support for multi-layer graph structures and layer-to-layer relationships.
- Added Graph sharing in Rooms for collaborative work.

#### 2. Gantt & Planning
- Added task dependencies with the ability to add and remove dependencies.
- Added manual phases as section dividers.
- Added a resizable actor/task panel.
- Added overdue indicators with the number of overdue days.
- Added predicted overdue indication when an event reaches 70% of its available time.
- Added contextual hints for overdue events.

#### 3. Forms, Accounts & Dashboards
- Added improved account visibility and period filtering on dashboards.
- Added sorting and filtering for Actor Bag and Account Templates.
- Smart Form now opens by default when a graph is opened.
- Added support for additional CDU components, including progress bars and improved input capabilities.
- Added speech-to-text/dictation support for multiline CDU inputs.

#### 4. Collaboration & Meetings
- Added recurring meetings support in the UI.
- Improved screen-sharing integration with meeting transcription: recording of the screen-sharing start event; transcript visibility during screen demonstration.
- Added improved meeting and transcription behavior for collaborative sessions.

#### 5. Accessibility
- Improved the Simulator chatbot widget to better align with Web Accessibility / WCAG requirements.

#### 6. Performance & Reliability
- Optimized Graph and Form list requests.
- Optimized graph update handling to reduce flickering during real-time updates.
- Improved browser memory behavior during multi-participant screen sharing.
- Improved database performance for transaction creation and counter operations.
- Improved runtime and frontend deployment infrastructure.

#### 7. Graph & Gantt UX
- Improved graph navigation, hole rendering, and connection editing.
- Improved visualization and interaction with holes and nested graph structures.
- Improved Gantt layout, resizing, overdue indicators, and task navigation.
- Improved actor and layer selection workflows.
- Improved Graphs, Actor Bag, and Account Template list usability with sorting and filtering.
- Improved Smart Form and CDU interaction patterns.

#### 8. Security
- Strengthened cross-origin messaging and frontend security controls.
- Improved access-control handling across actors, events, widgets, and deleted entities.
- Improved protection of application and deployment configuration secrets.

#### 9. UI Consistency
- Added and standardized reusable UI Kit components such as Accordion, EmojiPicker, Link, and Recurring Meetings.
- Updated the AI Console UI according to the latest design system.
- Improved visual behavior of Graph details, dashboards, dialogs, dropdowns, chips, and navigation elements.

### Bug Fixes

#### 1. Permissions & Access
- Fixed incorrect redirects for users without Actor access.
- Fixed access checks for deleted Actors.
- Fixed cases where global user permissions could be incorrectly restricted by local Actor roles.
- Fixed permission changes not being reflected until a page refresh.
- Fixed incorrect widget navigation after access rights were removed.
- Fixed repeated access prompts when opening public meeting links.
- Fixed Firefox-specific 403 access issues.

#### 2. Graphs & Holes
- Fixed holes not appearing immediately after conversion or editing.
- Fixed holes not being displayed correctly after graph changes.
- Fixed incorrect behavior when replacing hole Actors.
- Fixed transitions not appearing immediately after hole replacement.
- Fixed hole values not being preserved after editing.
- Fixed validation states not being highlighted correctly when closing holes.
- Fixed incorrect connection behavior after adding transactions to hole connections.
- Fixed connection types changing incorrectly after closing holes.
- Fixed hole link counters not updating correctly.
- Fixed incorrect positioning and rendering of hole connections.
- Fixed graph names being lost during import/export.
- Fixed several layer search and layer rendering issues.

#### 3. Dashboards, Forms & Accounts
- Fixed accounts not appearing on dashboards after creation.
- Fixed dashboards displaying no data in certain accounts.
- Fixed incorrect account values and date ranges in dashboards.
- Fixed incorrect field rendering when selecting users.
- Fixed errors when creating Actors on new layers.
- Fixed incorrect values shown in Actor Bag metadata.
- Fixed issues with dashboard title visibility.
- Fixed UI errors when hovering over chips and interacting with filters.

#### 4. Gantt
- Fixed completed events incorrectly appearing as overdue.
- Fixed overdue text overlapping the overdue label.
- Fixed incorrect overdue calculations and indicators.
- Fixed Gantt rendering and interaction issues after graph changes.

#### 5. Meetings & Screen Sharing
- Fixed missing call exit events in transcription.
- Fixed incorrect participant counts after network reconnection.
- Fixed meeting sidebar scrolling issues.
- Fixed transcript and screen-sharing synchronization issues.
- Fixed browser memory growth during multi-participant screen sharing.

#### 6. UI & Stability
- Fixed broken dropdown positioning and dialogs being hidden behind other UI elements.
- Fixed incorrect Trash page column alignment.
- Fixed PDF rendering errors.
- Fixed Firefox session expiration issues.
- Fixed HTML entities being rendered incorrectly in bot prompts and responses.
- Fixed several Smart Form, Event, Chat, and navigation UI issues.
- Fixed multiple production and deployment configuration issues.

## [0.3.74] - 2026-08-19
### Helm changes
- server: render optional `webConfig.posthog` (apiKey/apiHost/uiHost) into control.yml (CE-15855) —
  front-end reads it from /api/1.0/init; block is omitted when values have no `webConfig.posthog`.

## [0.3.73] - 2026-07-01
### Helm changes

- Applications versions:
  - server - 5.171.0
  - frontend - 5.171.0
  - realtime - 3.14.0
  - control-tasks - 2.81.0
  - widget - v1.96.0
  - claude-code-api - 1.3.0
- Dependencies:
  - account - 3.29.3 (minimum required Account/SingleSpace version)

### Improvements / New Features

#### 1. AI & MCP Integration
#### 2. Smart Forms Lifecycle
#### 3. Graph & Visual Modeling
#### 4. Public API Expansion
#### 5. Data Export Tools
#### 6. Dashboards & Charts
#### 7. Meetings & Collaboration
#### 8. Content Editing Experience
#### 9. Attachments & Actor Panels
#### 10. Performance & Scalability
#### 11. Platform Observability
#### 12. UX & Navigation

### Bug Fixes

#### 1. Access & Permissions
#### 2. Graph & Actor Operations
#### 3. Dashboards & Charts
#### 4. Meetings
#### 5. Text Editor & Formatting
#### 6. Tags, Filters & Events
#### 7. Backend & API Stability


## [0.3.71] - 2026-05-27
### Helm changes

- Applications versions:
  - server - 5.166.0
  - frontend - 5.166.0
  - realtime - 3.12.0
  - control-tasks - 2.77.0
  - widget - v1.91.0

### Improvements / New Features

#### 1. Open task actor from Gantt mode
#### 2. Progress for task actor in Gantt
#### 3. Add edge title without editing it
#### 4. Widget: Create reaction with attachments via single API flow
#### 5. Dashboards: Migrate to Chart.js 4.5.1
#### 6. Preserve per-file editing history and cursor position in ScriptEditor
#### 7. Add editing actor title in graph

### Bug Fixes

#### 1. [Simulator] Screen Share Not Syncing Slides for Viewers During Presentation
#### 2. Actors bag > Accounts > Dashboard: transactions sent today are displayed under incorrect dates
#### 3. 500 Internal Error occurs when changing owner of actor
#### 4. Different number of fields displayed in filter and dashboard
#### 5. Bold text in event creation changes structure


## [0.3.70] - 2026-03-18
### Helm changes

- Applications versions:
  - server - 5.156.0
  - frontend - 5.156.0
  - realtime - 3.10.0
  - control-tasks - 2.75.0
  - widget - v1.87.0

### Improvements / New Features

#### 1. User Tagging Logic in Event Comments (Group Users Support)
#### 2. Implement Account & Currency Search API with Vector Search Support
#### 3. Automatic Callback for the Missing Call Participant
#### 4. autoSubmit timer activation with visibililty changes & maxCount 500
#### 5. Documentation for Realtime API pages/realtime
#### 6. API-based Grouping of Events into Hierarchical Folders (Graph-Based, Infinite Nesting) [front-end]
#### 7. Add In-Product User Guide for Collaborative Code Usage in Smart Forms Editor
#### 8. Access Requests for Actors and Meetings — Backend Migration
#### 9. Add push notifications for actor access requests
#### 10. CDU Refresh logic
#### 11. Meeting room - user extension
#### 12. Document MainMenu postMessage navigation and Comments autoScroll

### Bug Fixes

#### 1. Incorrect time displayed in email notification (Due date / Created)
#### 2. Numeric text value is rounded in Text field
#### 3. Access request buttons do not disappear after granting permissions
#### 4. Delay when joining a meeting — no UI feedback after clicking "Join Meeting"
#### 5. Same Tag Can Be Selected Multiple Times
#### 6. Invalid visibility value breaks dropdown behavior
#### 7. Script Import Styles Cache Refresh Issue
#### 8. Multiselect crashes when entering "[" in the search field
#### 9. Error when creating a connection – Cannot read properties of undefined (reading 'laId')
#### 10. Show latest reactions disappears after creating a reply
#### 11. Error when selecting multiple smart chips in comments
#### 12. User is redirected to 403 page when changing graph settings or clicking dashboard pin with mixed permissions
#### 13. Filter Counter Is Not Updated in Real Time
#### 14. Error Cannot read properties of undefined (reading 'laId') When Moving State with Actors Between Layers
#### 15. User cannot remove their reaction (signature)
#### 16. Sign button state is not restored after internet connection is recovered
#### 17. CDU: Content loop changes issue with definition refs


## [0.3.69] - 2026-02-18
### Helm changes

- Applications versions:
  - server - 5.152.0
  - frontend - 5.152.0
  - realtime - 3.9.1
  - control-tasks - 2.72.1
  - widget - v1.85.0

### Improvements

#### 1. Script Editor: Attachments Folder with Pseudo-link References
#### 2. CDU: First-Level Icon Menu
#### 3. Improve Actor Valency List UI (Actor Name Truncation Fix)
#### 4. Add Custom Size Configuration for Custom Bar Widgets
#### 5. description field not populated when creating/editing flowchart
#### 6. Add API endpoint to update Smart-Forms JSON configuration
#### 7. Automatic Call Recording: Server-Side Stabilization
#### 8. Video Calls: Avatar Display Logic Update
#### 9. Feasibility Analysis and Scope Estimation for Collaborative CDU Development
#### 10. CDU Documentation Extension: Event Management in the widget Component via allowedEvents
#### 11. New dashboard type KPI Card

### Bug Fixes

#### 1. Account Type Persistence When Editing a Dashboard
#### 2. AI Console does not close when clicking the close icon; session is not terminated
#### 3. New comment is not displayed automatically and counter is not updated
#### 4. Actor shadow is displayed incorrectly and actor is not centered in cell after expanding event
#### 5. Filter settings are not saved on first attempt (deleted columns are restored after refresh)
#### 6. Invitation field does not appear after entering a full email address
#### 7. COMFY UA — Second template inserts into the middle of another template
#### 8. COMFY UA — Second template inserts into the middle of another template
#### 9. Avatars appear "speaking" in Safari even when microphones are muted
#### 10. Close button unavailable while large video is loading
#### 11. Form search does not return all available forms
#### 12. Incorrect user order in UI search results — does not match API response
#### 13. [Prod] User avatars stop displaying in calls with many participants
#### 14. Checkboxes from the bottom form overlap another form when sharing an actor
#### 15. Bug at typing Cyrillic characters in reaction form input field
#### 16. Bug at Cyrillic Input Field

## [0.3.68] - 2026-01-21
### Helm changes

- Applications versions:
  - server - 5.148.0
  - frontend - 5.148.0
  - realtime - 3.8.0
  - control-tasks - 2.71.0
  - widget - v1.82.0
- Comment out `apiSecret` field in `global.control.corezoid` configuration in values.yaml

### Improvements

#### 1. Change debit Logic in Valency — Delete Link Instead of Actor
#### 2. Search and Tagging Optimization in Events
#### 3. Rules for Automatic Start/End Date Handling for Events
#### 4. New system accounts for stream counters
#### 5. Global menu switcher Static - Smart Form
#### 6. Deferred File Upload in AI Console
#### 7. Account header click does not expand statistical accounts
#### 8. Actor Bag: Missing Active Highlight for Open Action Menu

### Bug Fixes

#### 1. Unread Message Counters Not Updating for Messages Sent via Widget
#### 2. Unread message counter is displayed when switching between events
#### 3. Dashboard rename: impossible to select text with mouse
#### 4. Fix Resizer Visibility and Dragging Behavior in Split View
#### 5. Connection between actor and dashboard disappears after editing the dashboard
#### 6. [Prod][Meeting] Two different microphones are shown as selected at the same time
#### 7. Color picker appears under neighboring elements
#### 8. Transfer button appears when resizing the browser window
#### 9. Microphone and camera dropdown does not close correctly
#### 10. Message counter is not reset when navigating between events
#### 11. Error when dragging state onto actor – Cannot read properties of undefined
#### 12. Pasted text in event description overflows container and has no scroll
#### 13. Users are not added to "ALL" chats and starring a chat returns 403 error

## [0.3.67] - 2025-12-24
### Helm changes

- Applications versions:
  - server - 5.145.0
  - frontend - 5.145.0
  - realtime - 3.7.2
  - control-tasks - 2.68.0
  - widget - v1.80.0
- Enabled ctrl-sim-api by default (`global.control.ctrl_sim_api.enabled: true`)
- Added Kafka broadcast configuration support to control-server
    - Enable/disable broadcasting via config flag (`kafka.broadcast.enabled`)
    - Configurable Kafka broker connections (`kafka.broadcast.brokers`)
    - Topic names for transactions and actors broadcasting
    - Retry configuration with customizable retries and initial retry time
    - Reference documentation: pong-server repository KAFKA.md

### Improvements

#### 1. Incorrect Data in the createAttachments Event (Attachment Sent from a Snippet)
#### 2. Fixing Export Issues When Limiting Export Levels
#### 3. Import/Export - Simulator API Key Owner Operations
#### 4. Custom Modal Width and Height via CSS Variables
#### 5. Fixing BBCode Editing and Rendering Behavior
#### 6. Hide BBCode Tags in Notifications
#### 7. Implement Drag-and-Drop Reordering for Select Field Options
#### 8. CDU Library Updates Documentation
#### 9. Real-Time Public API for Smart Form Files
#### 10. Add resettable option to the Edit component in CDU
#### 11. Add widget config channel for default widgets
#### 12. Fixing Actor Image Import Issues
#### 13. Migrate Redis client from go-redis to rueidis

### Bug Fixes

#### 1. Non-Functional "Open in New Tab" Button in the Widget
#### 2. Implement Auto-Resize (Fit to Window) for Files in Widget
#### 3. Unread Message Counters Not Updating for Messages Sent via Widget
#### 4. Incorrect Link Count Displayed on Graph After Moving Actors Between Layers
#### 5. Incorrect Stream Counter Display for "Viewed" Reaction
#### 6. CDU script is not displayed in the header after exiting split mode
#### 7. Unable to open individual account dashboard from actor dashboard
#### 8. Snippet Deletion Visibility Bug
#### 9. Dashboard list unexpectedly opens when switching screens
#### 10. Snippets are duplicated in the search list
#### 11. Incorrect actor count in list and counter after deletion and search
#### 12. Incorrect behavior when sharing permissions after removing a user

## [0.3.66] - 2025-12-03
### Helm changes

- Applications versions:
  - server - 5.142.0
  - frontend - 5.142.0
  - realtime - 3.7.2
  - control-tasks - 2.65.0
  - widget - v1.77.0

### New Features

#### 1. Implement the "Hole" Entity on the Graph as a Debit Transaction Representing an Empty Slot for One Actor
#### 2. [Front-end] AI Pipes implementation UI
#### 3. [Backend] Implement back-end for AI Pipes

### Improvements

#### 1. Fix iframe Event Opening Behavior
#### 2. Search Accounts by ID
#### 3. Fix Operator Nick Persistence & Reply Display
#### 4. Actor Valency Search Functionality [back-end]
#### 5. Save Frequently Used Custom Colors in the Base Color List (Actors and Edges)
#### 6. Add a Default List of Base Colors for Graph Edges
#### 7. Header Checkbox Logic in Paginated Table
#### 8. Customizing Select Dropdown Items
#### 9. API for Counter Management
#### 10. [front-end] Global Actor Search on Graph (Including Non-Loaded Actors)
#### 11. Split Valency Accounts into Parent & Owner + Ownership Transactions [front-end]
#### 12. Actor Valency Search Functionality [front-end]
#### 13. Actor Valency Structured View
#### 14. Change of Ownership via Valency Transactions [back-end]
#### 15. Add form filter to actor search in graph
#### 16. Global Actor Search on Graph (Including Non-Loaded Actors)
#### 17. Transaction Filter API Optimization
#### 18. Implement quoting in widget/console with the ability to optionally disable quoting
#### 19. Add a parameter to block file drag-and-drop in chat
#### 20. Graph nodes update after block form adding [back-end]
#### 21. Add Hole and Actor from Valency Accounts
#### 22. Add Hole via Graph Context Menu [front-end]
#### 23. Display Actor as Block Form (2+ Forms on Actor)
#### 24. Set up automated Storybook deployment to production server
#### 25. Event List Redesign
#### 26. Displaying the First Frame of an Animated Avatar
#### 27. Hide header zone in eventsWidget via query parameter
#### 28. Change Actor Representation on the Graph - Form Settings [front-end]
#### 29. Change Actor Representation on the Graph - Form Settings [back-end]
#### 30. Correcting the dimensions of user avatars and static images in calls
#### 31. Add the ability to fully edit an event similar to the creation window
#### 32. Implement a universal search across chats and contacts similar to the tag search
#### 33. Share actor - sort users by date of interaction and domain [front-end]
#### 34. Auto-scroll not working for new messages in split mode
#### 35. Sprint 179 Grooming Coordination
#### 36. Active Meeting Indicator (Red Camera Icon)
#### 37. Optimize Comment Display for Collapsed User List
#### 38. Display Comments - Replace Long Links in Meeting Avatars
#### 39. Implement Global Mute/Unmute Functionality for AI Agent
#### 40. Displaying a comment icon while writing on the graph
#### 41. Add E-Sign Role (Digital Signature) and Combined Signing Flow [front-end]
#### 42. Split the Signature Stream into Regular Sign / Digital Signature [front-end]
#### 43. Extend API key scopes for Simulator.Company — add actor.verification
#### 44. [back-end] Add ability to create statistical account types
#### 45. Displaying the Number of Replies in Comment Preview on the Graph [back-end]
#### 46. Displaying the Number of Replies in Comment Preview on the Graph [front-end]
#### 47. Add Digital Signature Accounts for Actors and Users
#### 48. Split the Signature Stream into Regular Sign / Digital Signature [back-end]
#### 49. Add Role for Digital Signature and Combined Sign Flow
#### 50. Displaying Images Sent in Comments During a Call
#### 51. Add AI Agent Voice Control Feature
#### 52. Switch from actorId to actorRef + workspaceId in Console Simulator.Company configuration
#### 53. Unify Call Opening Behavior in Browser Tabs
#### 54. Comment Window Positioning on Graph
#### 55. Implement Modal Component for UI-Kit
#### 56. Create a new CDU Menu component for menu creation
#### 57. Share actor - sort users by date of interaction and domain [back-end]

### Bug Fixes

#### 1. AI Console Resizes When Moving the Mouse After Width Adjustment
#### 2. Unable to scroll graph to the left using trackpad after scrolling the sidebar
#### 3. Shared account dialog does not display users and groups with access
#### 4. Quote displays only part of the selected phrase
#### 5. Stream window cannot be moved — it appears underneath the side panel
#### 6. Tooltip displays incorrect and non-informative data for events with tags
#### 7. Unable to create a connection between actor copies
#### 8. [Guest] Action buttons on the graph are active
#### 9. Notifications are not displayed when muting or sending an unmute request
#### 10. Smart Form copy not created after page refresh despite success notification
#### 11. Multiple identical requests triggered when hovering over an actor link
#### 12. Comment window opens partially hidden
#### 13. Chat window opens in the wrong position in multi-window mode
#### 14. Security patch for the actor name field
#### 15. [Mozilla] Error when deleting a connection — "Uncaught TypeError: can't access property 'focus', this.refEdit.current is undefined"
#### 16. Deleting a styles file in Smart Forms editor causes white screen
#### 17. Page styles not applied to Smart Form embedded in chat widget
#### 18. Comment from Live stream not appearing in transcript during active call
#### 19. Microphone is not selected in the list
#### 20. TypeError when editing dashboard — Cannot read properties of undefined (reading '0')
#### 21. Invoice total is not displayed after switching from Credit to Total
#### 22. TypeError: Cannot read properties of null (reading 'current') when clicking on user actor
#### 23. Share Button on Graph Displays Outdated Access List
#### 24. Event Streams Disappearing (only ALL visible)
#### 25. Graph > Dashboard settings: Search behavior and view should be fixed
#### 26. Chat List Pagination Fix Without Scroll
#### 27. Fix video avatar overlay on text and menu elements during calls
#### 28. Host rights are not transferred to another user
#### 29. Unexpected Behavior in Chart Title Field
#### 30. Actor detaches from state after state rename & move
#### 31. Fix Condition Block Removal in Actor Verification Form
#### 32. Sound notification toggle button is hidden
#### 33. Snippet Deletion Visibility Bug
#### 34. Search results include actors that do not match the search criteria
#### 35. Simulator Widget Unread Counter Not Clearing Automatically
#### 36. Add to folder button is active for Guest user
#### 37. Cursor remains in stream mode after closing the stream window
#### 38. New layer is created instead of displaying imported system layer
#### 39. Unified Display of Renamed Attachment File
#### 40. Images are added incorrectly to the graph
#### 41. Form list layout breaks intermittently when creating an actor on the graph

## [0.3.65] - 2025-10-29
### Helm changes

- Applications versions:
  - server - 5.137.3
  - frontend - 5.137.1
  - realtime - 3.6.0
  - control-tasks - 2.61.0
  - widget - v1.72.0
  - account - [3.21.0](https://github.com/corezoid/account/releases/tag/0.2.33)

### Improvements / New Features

#### 1. Implement Electronic Digital Signature in Events
#### 2. Add Digital Signature Configuration to Control-Server
#### 3. Implement API to get the widget actor by actor ref + workspace ID
#### 4. Graph Comments – Avatars & Last Comment Text
#### 5. Replace the logic of copying a link to an actor in the graph through the context menu
#### 6. Add weekday display option for Line and StackedBar dashboards
#### 7. Add a visual representation of a pinned actor icon on the graph for text, image, and block actors
#### 8. Integrating the Comment Stream in "Graph" Chats
#### 9. Auto and Manual Refresh for Comment History
#### 10. Comment Deletion on Graph and Stream Synchronization
#### 11. [front-end] Custom Filters Cache Invalidation with Date Display
#### 12. [back-end] Custom Filters Cache Invalidation with Date Display
#### 13. Add unique install key for one-time deployable SmartForm
#### 14. Реализовать нативную функцию «История коммуникаций» в консоли Simulator.Company
#### 15. Добавить кнопку "+" в консоль для управления кастомными скриптами (Simulator.Company)
#### 16. Доработка API взаимодействия с реакциями (Закрепить реакцию) в Simulator.Company
#### 17. Доработать механизм инициализации webWidget в Simulator.Company для поддержки новых версий
#### 18. Сохранение полезной нагрузки (data) и мета-информации при пересоздании AI реакции
#### 19. Добавить параметр сортировки sort (asc/desc) в API /papi/1.0/sip/transcription/{actorId}

### Smart Forms

#### 1. Smart Forms Constructor Opens Random Stage Instead of Default Develop
#### 2. Smart Forms Editor – Fix Clipboard Operations in Style File

### Bug Fixes

#### 1. Widget shows stale session state on reopening
#### 2. User list opens incorrectly
#### 3. Image preview not scaling to widget width in Simulator
#### 4. Smart Forms pages with "error" in title not rendering
#### 5. Fix push-to-talk permanent mic activation on first spacebar press
#### 6. Attached file is not visible when adding a comment
#### 7. Error "Duplicate reaction" when creating a new chat
#### 8. Event Streams Disappearing (only ALL visible)
#### 9. Microphone turns on when pressing space in a meeting
#### 10. Simulator Smart Forms documentation tab title displays "-" instead of page title
#### 11. 403 error appears when clicking the Back button
#### 12. Clicking Back after refreshing the graph redirects to the Events page instead of the Graph page
#### 13. [PROD] White screen appears when switching events in split mode
#### 14. Guest user can create comments
#### 15. maxRecursionLevel parameter is not passed during graph import

## [5.135.0] - 2025-10-15
### Helm changes

- Applications versions:
  - server - 5.135.0
  - frontend - 5.135.0
  - realtime - 3.6.0
  - control-tasks - 2.60.1
  - widget - v1.70.0
- Added global service annotations support via `.Values.global.service.annotations` following singlespace pattern
- Added digitalSignature configuration support to server webConfig
    - scriptUrl configuration for digital signature script
    - callbackUrl template with publicApiUrl and actorId placeholders
    - allowedProviders array configuration (supports diia, file, pb)

## **Attention**! This Simulator version works with Account app version 3.21.0 or higher.

### Improvements / New Features

#### Graph & Comments
#### 1. Implemented adding comments to graph cells
#### 2. Implemented centering on comment coordinates
#### 3. Implemented "History" tab for graph layer changes
#### 4. Implemented actor-specific history view within the layer
#### 5. Implemented comment creation design on the graph
#### 6. Implemented ability to reply to a comment
#### 7. Implemented displaying author in comments
#### 8. Implemented unified stream for layer comments
#### 9. Implemented commenting on the same cell as the actor (duplicate in actor stream)

#### Events & Navigation
#### 10. Implemented simultaneous sorting in filters by account and by date

#### Actors & Timeline
#### 11. Implemented adding start and end date for actors
#### 12. Implemented logic for displaying time coordinates
#### 13. Implemented displaying actor end date on graph
#### 14. Implemented displaying inactive users in Simulator

#### Chat Widget & Messaging
#### 15. Implemented fix reply context display in Simulator widget
#### 16. Implemented real-time filter updates: Expanded Actors
#### 17. Implemented improved UX interaction with close and collapse buttons in chat
#### 18. Implemented new reaction type (suggestion) for AI Assistant
#### 19. Implemented Form ID display and copy chip to actor cards

#### UI & UX
#### 20. Implemented cross cursor UI improvement
#### 21. Implemented fix text selection via key holding (Shift/Command) in event description and comments
#### 22. Implemented autoscroll during resize: Expanded Actors
#### 23. Implemented improved comment creation design on the graph

#### Performance & Memory
#### 24. Implemented Simulator memory leak in split mode/actor bag fix

#### API & Webhooks
#### 25. Implemented copy user rights webhook handler
#### 26. Implemented webhook event types management in Simulator for API Keys
#### 27. Implemented adding user activity metrics to Grafana (similar to API Key Activity)
#### 28. Implemented asynchronous user rights replication

#### Smart Forms
#### 29. Implemented chat panel buttons overflow menu
#### 30. Implemented adding reactions/comment transactions display in actor history
#### 31. Implemented button visibility in Smart Forms (checking default type when using changes)
#### 32. Implemented "shared script" prefix removal

#### Dependencies
#### 33. Upgraded LiveKit to v1.9.1 and Egress to v1.10.0

### Bug Fixes

#### 1. Fixed comment window scrolling when adding a comment at page bottom
#### 2. Fixed incorrect display of long URLs in meeting comments
#### 3. Fixed enhanced display of comments during a meeting
#### 4. Fixed quote navigation broken in Events module
#### 5. Fixed redirect 205 + viewModel triggers submitOnChange (edge cases)
#### 6. Fixed duplicate messages display on widget scroll
#### 7. Fixed duplicate push notifications when multiple Simulator tabs are open
#### 8. Fixed all reply messages are deleted when using Decline
#### 9. Fixed Actors Bag real-time filter updates show unfiltered actors
#### 10. Fixed incorrect display of Created date in events
#### 11. Fixed script window is displayed incorrectly (not adaptive to script size)
#### 12. Fixed text display issue in console input field
#### 13. Fixed call properties window is displayed incorrectly in split mode
#### 14. Fixed usernames are misaligned in chats
#### 15. Fixed error when clicking actor menu in Smart Form
#### 16. Fixed smart forms - button visibility disabled not working with default type when using changes
#### 17. Fixed cancel button does not work on the layer account selection tab
#### 18. Fixed error when creating a connection
#### 19. Fixed error when switching between layers - cannot create edge
#### 20. Fixed online signature count is not updated correctly
#### 21. Fixed leave call button can be clicked multiple times
#### 22. Fixed different TOP results when selecting different numbers of bars
#### 23. Fixed quick menu closes automatically on the graph
#### 24. Fixed audio plays even when speaker is muted
#### 25. Fixed cannot edit added hyperlinks in Safari
#### 26. Fixed connections are not transferred when moving actors to another layer
#### 27. Fixed call loading indicator is misaligned and partially hidden
#### 28. Fixed incorrect message "the chart works on the All time period"
#### 29. Fixed notification issues (PUMB)
#### 30. Fixed graph layer access: "Create New Layer" and search don't work after re-login when user lacks access to previously selected layer

## [5.132.0] - 2025-09-24
### Helm changes
- Applications versions:
  - server - 5.132.0
  - frontend - 5.132.1
  - realtime - 3.5.0
  - control-tasks - 2.59.1
  - widget - v1.67.0

### Smart Forms

#### 1. Fixed incorrect CSS class order handling in the constructor
#### 2. Resolved issue where menu items became unavailable after sharing a script
#### 3. Corrected problem where account was displayed on an actor after adding or updating a formula
#### 4. Fixed preview container overflow in the editor
#### 5. Corrected handling of + sign incorrectly displayed in the graph center
#### 6. Fixed constructor not supporting @import url("...")

### Simulator & Chat Widget

#### 1. Added drag & drop file upload support in chat widget
#### 2. Implemented full-screen image preview in chat widget
#### 3. Fixed widget crash when resizing with incorrect date display in dashboard

### Dashboard & Graphs

#### 1. Corrected date display issues during resizing
#### 2. Fixed account disappearing from actor after tag removal (now correctly moves to Untagged)
#### 3. Implemented input field binding to blocks
#### 4. Corrected incorrect placement of actors when screen sharing in read-only mode

### Reactions & AI Assistant

#### 1. Added new "suggestion" reaction type for AI Assistant
#### 2. Fixed issue where reactions were not recorded in logs
#### 3. Corrected display of "Reaction Done" in transcription

### API & Backend Enhancements

#### 1. Actor API enhancement: support for groupId and type
#### 2. Implemented API user event grouping

### Meetings & Collaboration

#### 1. Introduced meeting comment sharing
#### 2. Implemented prefill logic for events in Meetings and Live streams, including automatic linking to streams

### UI & UX Improvements

#### 1. Added empty field (null) check in filter settings
#### 2. Implemented autoscroll during area selection
#### 3. Improved autoscroll during resize for images, blocks, text, and states

## [5.131.0] - 2025-09-17
### Helm changes
- Applications versions:
  - server - 5.131.1
  - frontend - 5.131.0
  - realtime - 3.5.0
  - control-tasks - 2.59.1
  - widget - v1.66.0

### 🎯 New Features & Enhancements

#### 💬 Communication & Meetings
#### 1. Enhanced Meeting Experience
- 🎙️ Visual microphone activity indicator during calls in Simulator
- 👥 Support for participation in meetings from multiple devices (parallel sessions)
- 🔄 Media control across multiple devices (mic, camera, screen sharing)
- 📝 Live Meeting Widget — Transcription & display improvements
- 🎵 Audio error text in meeting callback notifications
- ✋ Enhanced call reactions

#### 📊 Smart Forms & Data Management
#### 2. Smart Forms Improvements
- 📈 Create graphs for all Smart Forms
- 🎨 Add styleClass support for tooltip in Smart Forms
- 📄 Add page-level style files support in Smart Forms constructor
- 🔄 Add submitOnChange attribute support for copy component in Smart Forms Simulator
- 🏷️ Smart Forms: Replace data-testid selectors with semantic CSS classes
- ⚙️ Add "Valency Rules" section to Form Settings [front-end]
- 📋 Smart form instead of static tiles in Events / Actor Bag / Graphs

#### 🔍 Search & Filtering
#### 3. Advanced Search Capabilities
- 🔎 Vector Search Implementation with Milvus
- 📁 Расширение API для поиска и получения форм (возврат description и открытие search API для backend)
- 🎯 Add parameter for filtering streams by actorId in Events widget component
- 📤 Implementation of Data Export from Actor Bag Using Filters
- 💾 Export Filter Settings

#### 📱 UI/UX Improvements
#### 4. Interface Enhancements
- 💬 Add ability to resize chat list in Simulator
- 🔄 Change unread arrow behavior to instant scroll-to-bottom
- 📋 Add "Copy name" option to account context menu in Simulator Account section
- 🎨 Smooth Collapse of Top Menu
- 💀 Add skeleton loader for chat list in Simulator streams
- 🖼️ Display Collapsed Actor Indicators for "text", "block", and "image" Actors
- 🔄 Automatic Focus on Input Field When Opening the Console
- 📊 Enhance the display of accounts on the edge actor in the graph
- 🏦 Actor Valency Accounts

#### 🔧 System & API
#### 5. Backend Capabilities
- 🔄 TTL for Files in Simulator at the Workspace Level
- 💰 Add highPrecision GET Parameter to Financial Account Balances API
- 🔐 Добавить поддержку параметра hidden в API редактирования реакций
- 📊 Event Widget - Add Details View Support
- 🎯 Add new transfer type without amount validation
- 📝 Transactions and Dynamic Transcription During a Call
- 👁️ Show all workspace meetings to owner
- 🎯 Displaying Active Participants in Live Mode

### 🐛 Bug Fixes

#### 🎤 Audio & Meeting Issues
- ✅ Call button not working in contact book
- ✅ Meeting: sometimes cannot select microphone
- ✅ Muted speaker unexpectedly resumes playing audio after 10-30 seconds
- ✅ Microphone device list is not clickable on meeting preview until mic is enabled
- ✅ Selected microphone is not saved after joining a meeting
- ✅ No audio in meeting for specific user; mic and speaker controls unresponsive, while others have no issues
- ✅ Camera selection unavailable until enabled on preview, and choice isn't saved when joining meeting
- ✅ Live Meeting counter does not decrease after deleting rooms
- ✅ Audio Device Menu Overlaps and Fails to Close

#### 💬 Chat & Messaging
- ✅ Numbered lists are not formatted in event descriptions and chats but work in comments
- ✅ Actor list is shown instead of script list after clearing search
- ✅ Space character is deleted in stream filter search, making it impossible to enter two-word queries
- ✅ Incorrect message grouping with metaInfo.originalUser in chat mode
- ✅ Messages in UI simulator chat are displayed in incorrect order
- ✅ Text selection is lost when adding a hyperlink
- ✅ Reply link is displayed in the center of the screen instead of near the message
- ✅ Incorrect Display of Quoted Comments
- ✅ Scrolling to Quoted Text Does Not Work in Split Mode
- ✅ Unable to delete tag chip or continue typing after inserting tag in comments
- ✅ Tag creation window is overlapped by Snippets window in Chats

#### 🖥️ UI & Display
- ✅ CDU. In case of saving incorrect code in Scripts locale infinite 'Saving...' is shown on UI
- ✅ Incorrect icon update after signing message
- ✅ Cannot insert chip in actor profile card — chip popup is hidden
- ✅ Inconsistent image behavior in header when collapsing
- ✅ HTML tags and special characters are rendered incorrectly in actor history
- ✅ Emojis are displayed incorrectly when editing a script in the custom bar
- ✅ Column misalignment in the Transactions section
- ✅ Menu is hidden in Smart Forms
- ✅ "Graph" menu item appears with delay, causing accidental click on wrong item
- ✅ Table component disabled state interactions remain functional in Simulator Smart Forms
- ✅ Error message in AI Console is partially hidden
- ✅ Dropdown for period selection is hidden under dashboard
- ✅ Search panel for forms is shifted to the side

#### 🔄 Split Mode Issues
- ✅ [Events] Panel resize broken in Split mode
- ✅ Leave Call Button Hidden in Split Mode
- ✅ Universalizing Comment Functionality in Split Mode During Meeting
- ✅ Duplicate reactions on frontend in Simulator when scrolling in split mode
- ✅ Text selection buttons incorrectly scroll to comment input panel in Simulator Events Split mode
- ✅ Fix memory leak in Simulator Events Split mode cache
- ✅ Unread indicator position bug on push navigation
- ✅ Event Creation Window Does Not Open After First Click on "+" in Split Mode
- ✅ Improve skeleton loader logic for actor panel in split mode

#### 🎯 Other Fixes
- ✅ Account selection resets after choosing actors in a newly created workspace, requiring re-confirmation of "all accounts" selection
- ✅ Clicking "Starred" in Smart Forms also adds script to Custom panel
- ✅ Closing one account in Transactions filter closes all accounts
- ✅ Remove "Top menus" from Smart Form Settings
- ✅ Update the flag display on actor
- ✅ Script appears twice in the Sidebar after adding
- ✅ Dashboard stops working after reopening
- ✅ Transactions list shows data for the wrong actor when selected from the chart
- ✅ Unwanted horizontal scroll in Simulator Chats
- ✅ Change spacebar from toggle to push-to-talk mode
- ✅ Automatic reload of the support panel
- ✅ Incorrect display of screens in Live mode
- ✅ Autoscroll while dragging a edge beyond the graph boundary
- ✅ Top menu does not collapse

### 🔧 Technical Improvements
- 🔧 Actor Verification [front-end]
- 🔧 Dashboards - Account Balance View [front-end] [back-end]
- 🔧 Add Script Actor Menu on Graph
- 🔧 Mirror screen issue/Resolving the screen duplication issue when sharing a call window
- 🔧 Block Creation and Display Requirements
- 🔧 Cache actor reactions in Simulator
- 🔧 Flag Unification on Graph Actors - text/flowchart/image

## [5.127.0] - 2025-09-18
### Application Versions
- **server**: 5.127.1
### 🐞 Bug Fixes
- Server app: Bug fixes
- InitContainers: Updated PgBouncer image path

## [5.127.0] - 2025-09-15
### 🐞 Bug Fixes
1. Fixed database environment variables type conversion issue in `templates/_container_envs_db.yaml`
   - Added `| quote` filter to all database secret values to ensure proper string conversion
   - Resolves Kubernetes deployment error: "cannot unmarshal number into Go struct field EnvVar.spec.template.spec.containers.env.value of type string"
   - Affects: DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_NAME, DB_SSLMODE, DB_SLAVE_HOST, DB_SLAVE_PORT

## [5.127.0] - 2025-09-03 (Optional update)
- Refactor claude-code-api settings in subcharts.

## [5.127.0] - 2025-09-03 (Optional update)
- Refactor claude-code-api settings in subcharts.
- Refactor sim-vector settings in subcharts.
- Refactor sim-tei settings in subcharts.

## [5.127.0] - 2025-08-20
### Application Versions
- **server**: 5.127.0
- **frontend**: 5.127.0
- **realtime**: 3.5.0
- **control-tasks**: 2.58.0
- **widget**: v1.63.0
### 🛠️ Improvements
1. Actor verification added on back-end
2. Event notifications settings enhanced with granular executor/signer control (back-end and front-end)
3. Added `mute_notification` flag for Actor and Reaction API creation
4. Added `noRetry GET` parameter to transaction and transfer creation API endpoints to prevent retry attempts
5. Added option to inherit forms and accounts for child actors
6. Added UI parameter to hide text selection buttons
7. Added `styleClass` support at form level in Smart Forms protocol
8. Layer-level anisotropy setting implemented
9. Double-click behavior added for managing fullscreen and zoom
### 🐞 Bug Fixes
1. Fixed duplication of events in Simulator Events list during active mode operation
2. Fixed issue where two actors could be created in the same cell via connection
3. Fixed infinite loading when opening actor's multi-layer view
4. Fixed cursor jump when working with multiline text in comment input field
5. Fixed issue where shared users were not displayed after re-entering the script page
6. Fixed real-time updates not working in Event title and color in Stream
7. Fixed scroll to quoted text not working in Chats
### ⚙️ Other Changes
1. Disabled cron job `actorsFiltersSetTotal` by default
2. Convert nginx logs to JSON format in frontend and widget subcharts
3. Added "path": "$uri" field to JSON log format
4. All existing log fields preserved in JSON structure with proper escaping
5. Log format consistent between frontend and widget subcharts

## [5.126.0] - 2025-08-13
### Application Versions
- **server**: 5.126.4
- **frontend**: 5.126.0
- **realtime**: 3.5.0
- **control-tasks**: 2.57.1
- **widget**: v1.63.0
### ✨ New Features
1. 🎨 Added new left side menu structure
2. 🖱 Implemented actor creation via prompt node from selected text
3. 📄 Enabled actor creation from read-only text selections
4. 📝 Extended transcript with user action logging
5. 💬 Added inline quoting in call transcripts
6. 📊 Extended export graph interface with additional export parameters
7. 🤖 Integrated AI Console Sidebar
8. 🎥 Introduced new design for live meetings [front-end]
9. 🔄 Added support for auto-join and media control flags in standalone meeting room
10. 💬 Added stream management capability to Simulator's Chats section
11. 🛠 Fixed Simulator Smart Forms to support edit component with `required: true` rule
12. 🎧 Implemented call recording files compression with configurable levels
13. 📞 Replaced current call-waiting screen with a call-preview screen (Live)
14. 💬 Created initial screen for Chats section in Simulator.Company
15. 🔔 Improved global notification settings [front-end]
16. 🛎 Improved global notification settings [back-end]
17. 📌 Separated smart form pinning logic for Sidebar, Custom Bar, and Top Menus [back-end]
18. 📌 Separated smart form pinning logic for Sidebar, Custom Bar, and Top Menus [front-end]
19. ⚙️ Added "Valency Rules" section to form settings
20. ⚡ Automated creation of MetaNet forms in block diagrams
21. 🖋 Improved text formatting in events and chats
22. 🏷 Replaced system form names and added title/reference fields
23. 📑 Added column fixing functionality to CDU table component
24. 👤 Added user avatars to live event previews
25. 📄 Added "Collapse Child Actors" menu option for graph nodes
26. 📍 Added Current Position element to actor graph blocks with centering logic
27. 📞 Added ability to join a call by clicking on a card in live meetings section
28. 🔍 Fuzzy search for vectorized actor data
### 🚀 Improvements
1. 🔄 Reset edge type when renaming an actor
2. 📝 Allowed clearing values from disabled fields and saving changes
3. 👤 Replaced screen sharing icon with user avatar
4. 📚 Updated API documentation for filters
5. ⚙️ Updated process logic for actor creation confirmation
6. 🔍 Enabled zoom for split-screen sharing
7. ⚡ Optimized event stream loading performance
8. 📦 Added skeleton loader instead of preloader for split-mode in Events and Chats in Simulator
9. 🖋 Enabled text formatting via context menu
10. 🎨 Improved frontend menu item renderer for Sidebar and Header
11. 📂 Optimized event details loading with caching in Simulator split mode
12. 🔑 Increased JWT token expiration time for AI Console
13. 💳 Enhanced transaction statement
14. 🎯 Centered layer on actor when navigated from layer list
15. 📜 Implemented template menu collapse on scroll
16. 🖊 UI update for default form selection
### 🐞 Bug Fixes
1. 🖥 Fixed mirror screen issue and resolved screen duplication when sharing a call window
2. 🔙 Fixed back button being unclickable due to overlapping layout in chat widget
3. 📺 Fixed unstable display and premature closure of the screen selection window during sharing
4. ♻️ Fixed recursive window opening when accessing multi-window graph view
5. 🔇 Fixed issue where muting a group did not disable sound notifications
6. 📜 Fixed missing scroll in Participants tab
7. 🗂 Fixed regular actor being incorrectly displayed as a layer actor on the graph
8. & Fixed incorrect rendering of the ampersand (&) symbol in the Events section
9. ✏️ Fixed caret behavior when creating an event
10. ⚙️ Fixed inability to access the Settings submenu in collapsed menu state
11. 📂 Fixed database insertion error when importing specific graph files
12. 🗂 Fixed system layer opening by default and not being marked as selected
13. 🔑 Fixed issue where events created via API key appeared in chats with API key name
14. 🔢 Fixed incorrect stream counter behavior
15. 📩 Fixed chat opening incorrectly via email link or search
16. 🛠 Restored Chrome extension functionality previously removed from the codebase
17. 📑 Fixed multi-layer not opening on first attempt (infinite loading)
18. 🏷 Fixed incorrect display of category names in Chats
19. 🖊 Fixed drawing on both sides of an actor not being saved
20. 💬 Fixed quoted text not scrolling or highlighting properly
21. 📊 Fixed missing "Graph" tab in Events section when working in split mode
22. 🔄 Fixed unread message counters not working between different Simulator windows
23. 📏 Fixed event creation window resizing unexpectedly
24. 📐 Fixed table header overlap
25. 🖱 Removed double scrollbars in Transcriptions view
26. 📊 Fixed dashboard not expanding on layer
27. 🌐 Fixed connected streams not loading on redirect to events page
28. 💬 Fixed quoted text not scrolling correctly in the Chat tab
29. 🔄 Fixed read message counter not resetting properly in split mode
30. 📜 Fixed chip menu display issue on the graph
31. 🖱 Fixed horizontal scroll when replying to a long message in Simulator Chats
32. 🔗 Fixed link visibility and clickability in chat message preview
33. 📁 Fixed incorrect filename ("undefined") when downloading file via link
34. 🔄 Removed horizontal scroll in Simulator notifications window
35. 📜 Fixed scrollbar appearance after quoting text in chat
36. ❌ Fixed inability to close quick menu by clicking outside after text selection in script
37. 📌 Fixed negative actor count when deleting actors from a layer
38. 🤖 Fixed AI Console not replying to the first message
39. 📊 Fixed group headers in Smart Forms table scrolling instead of staying fixed
40. 💬 Fixed comment input opening far from selected text in transcription
41. 🖥 Extended realtime API method to launch widget console for a specific user

## [5.122.0] - 2025-07-16
### Application Versions
- **server**: 5.122.0
- **frontend**: 5.122.0
- **realtime**: 3.5.0
- **control-tasks**: 2.56.0
- **widget**: v1.62.0
### 🧠 AI Console, Actors & Automation
1. Integrated AI Prompt Node call via the "Add Content" button with feature highlighting
2. Enabled AI Actor creation via the "Add Content" button
3. Added API method for balance transfer between actors
4. Added support for Valence Actor Bag Layer rendering
5. Removed all front-end references to `GET /layers_links/vertical_links/:accId`
6. Assigned coordinates to actors in Parent Valency Graphs
7. Added tooltip for "AI Console" sidebar menu item
8. Renamed sidebar item and updated icon for AI Console
9. Preserved drawing and prevented unintended elements during actor renaming
10. Changed actor's short menu
11. Created endpoint for prefilled actor form (prompt node) [back-end]
12. Investigated `updated_at` field zero values in `actors_accounts` table
### 💬 Communication, Calls & Chat
1. Fullscreen view of the last shared screen in Mobile Call Simulator
2. Added "Participants" tab during active event calls
3. Fixed duplicate `sipCall` sent from Web Chat
4. Fixed incorrect chat list in the "All" section
5. Fixed HTML-escaped special characters in widget chat messages
6. Fixed error: `userId` must be a number when leaving a call
7. Improved UX for actor creation via link button
### 🛠️ UI/UX Improvements
1. Auto-opening of Details panel when changing connection type
2. Notification sync across browser tabs
3. Improved UI logic and text behavior in meeting settings
4. Fixed misaligned text editing area in block diagram
5. Fixed textfield not resizing with the block
6. Fixed quote text display during actor renaming
7. Adjusted icon colors across the UI
8. Fixed unread message counter disappearing after editing
9. Fixed focus jump between topic-select and events widget
10. Added hover highlighting for icons
11. Removed duplicate grouping elements in block diagram list
12. Fixed UI freezing after switching between events
13. Filled empty grid slots in odd-numbered layouts
### 🔔 Notifications
1. Implemented front-end for notifications management
2. [server] Excluded system/API users from realtime notifications
### 📦 Backend & Infrastructure
1. Performed video compression without changing video format
2. Created endpoint for prefilled actor prompt form
3. Enabled backend logic for live meeting recording
### 🐞 Critical Bug Fixes
1. Fixed bulk file download issue
2. Fixed infinite preloader when opening multi-layer actor
3. [Prod] Fixed error: `params/userId must be number` when leaving a call
4. [Prod] Fixed error: `Cannot read properties of undefined (reading 'getEdgeMidpoint')` when switching layers in graph

## [5.119.0] - 2025-06-25
- Application Versions:
  - server - 5.119.2
  - frontend - 5.119.0
  - realtime - 3.4.2
  - control-tasks - 2.56.0
  - widget - v1.61.0

### 🧠 Functional Enhancements
1. Integrated AI Prompt Node Call via Add Content and highlighted available features
2. Enabled quoting in transcripts
3. Enabled split screen sharing mode with auto-collapse
4. Enabled exclusive mode switching in Graph Editor
5. Added support for "center" alignment in Simulator embed widget
6. Enabled link opening from external sources via mobile Simulator
7. Implemented block-specific forms (front-end and back-end)
8. Extended call reaction functionality to support reactions for specific users (front-end)
9. Added negative reactions for entire call and transaction processing
10. Enhanced comment creation API with immediate attachment support

### 🛠 Fixes
1. Redirected to the Meeting Tab after accepting a P2P call
2. Fixed incorrect chat navigation from the bell icon 🔔
3. Ensured shared screen remains visible after tab switch in a call
4. Fixed data display issue on dashboards for the last day
5. Investigated and resolved DataCloneError when embedding call via iframe
6. Fixed periodic freezing during screen sharing in calls
7. Fixed incorrect display of last reaction time in Simulator chat list
8. Fixed incorrect behavior of quote in the description field
9. Prevented text selection reset in read-only event description
10. Fixed incorrect active state display in the Chats section
11. Fixed issue with disappearing unread messages list
12. Fixed missing attached files in chat list header
13. Fixed Smart Forms autocomplete clearing initial value on first click
14. Fixed chip behavior in comments
15. Fixed incorrect multilayer behavior on the graph
16. Fixed incorrect event list display in Events section
17. Fixed missing notifications for upcoming calls when a previous call was still active
18. Fixed unread counter not resetting after message is read
19. Fixed chat scroll jumping to top on switch
20. Corrected unread message counter colors in active chat
21. Fixed HTML rendering of chips in chat previews

### 🎨 UI/UX Improvements
1. Centered shared screen when zooming with touchpad
2. Highlighted active filters in UI
3. Displayed correct UI message when currencies are unavailable in Simulator accounts
4. Renamed "Actors bag" label to "Actor Bag" across Simulator interface
5. Redesigned the right panel in the Chats section
6. Added unread chat counters in the sidebar
7. Updated browser tab titles in Simulator to show "Chats" for P2P chats

### 🧩 Graph / Flowchart / Editor Enhancements
1. Added all Corezoid nodes to the Simulator flowchart editor
2. Grouped blocks in the flowchart editor menu
3. Assigned coordinates to actors on parent valency graphs (front-end)
4. Assigned coordinates to actors on parent valency graphs
5. Assigned coordinates to actors in the Actor Bag Graph
6. Implemented flowchart actor numbering
7. Preserved flowchart structure and links when copying to another graph
8. Refactored graph layer list (System vs Custom)
9. Handled errors when creating actors on the graph (undefined ID)
10. Added new blocks systematically to algorithm editor via API

### 🔧 Backend / Infrastructure
1. Implemented back-end logic for notification management
2. Added start_date and end_date fields to the actors table in control-tasks service
3. Optimized PostgreSQL master-slave architecture via API

### 🧼 Minor Behavior Changes
1. Suppressed system connection status messages in fullscreen Smart Forms
2. Synchronized call notifications across browser tabs
3. Synced live meetings with updates from other real-time events
4. Prevented group chat creation without required fields
5. Ensured transfer is visible without requiring graph refresh
6. Fixed skipSubmitOnChange behavior when value was unchanged
7. Prevented long form reference from overlapping the Owner field

## [0.3.53] - 2025-06-04
- Application Versions:
  - server - 5.116.7
  - frontend - 5.116.0
  - realtime - 3.2.0
  - control-tasks - 2.54.0
  - widget - v1.60.0

### 🏗️ Actor Accounts & Initialization
1. Automatically open all system accounts upon actor creation
2. Create time accounts - backend
3. Auto-transactions for new actors – Time Coordinates Accounts
4. Transactions to existing actors — Time Coordinates Accounts
5. Add time coordinates to actor - front-end
6. Account initialization for USER actors
7. Create coordinates accounts for all actors

### 🧩 Simulator Enhancements
1. Add freeze event handling in Simulator chat widget
2. Implementing commenting in transcription chat
3. Search through comments in P2P chats in Simulator
4. Unify default event tab behavior in Mobile Simulator
5. The logic of creating flowchart actors and edges through a plus on the actor
6. Add default color selection for flowchart actors
7. Enable line break in Flowchart Block Actor on Enter press

### 📊 Graphs & UI Updates
1. Update modal title text for graph renaming
2. Dashboards: minutes in end date do not match in Line chart display
3. Standalone meeting room URL for Smart Forms

### 💬 Communication & SIP
1. Control initial camera and microphone state in widget (type: twilio)
2. Audio and video settings not saved in SIP calls

### 🛠️ Miscellaneous Improvements
1. Implement folder creation via confirmation
2. Implement quoting functionality for comment fragments
3. Optimize GET /graph/links/:actorId endpoint
4. Optimize stream live view counter retrieval

## [0.3.52] - 2025-05-28
### Helm changes
- Applications versions:
  - server - 5.115.1
  - frontend - 5.115.0
  - realtime - 3.2.0
  - control-tasks - 2.53.1
  - widget - v1.59.0

### Added
- Added sim-tei subchart for Text Embeddings Inference (TEI) service
- Added global configuration support for sim-tei with all environment parameters
- Added conditional deployment based on global.simTei.enabled flag
- Added Apple App Site Association support to frontend subchart with configurable content
- Added AOS Association support to frontend subchart with configurable content
- Added Grafana alert rules for pong-server metrics
- Added comprehensive alert rules for HTTP requests, database performance, Redis connections, API Gateway, webhooks, system resources, and business processes
- Added Grafana alert rules for control-tasks metrics
- Added GitLab saver configuration to control-tasks for saving graph data to GitLab repositories

### 📊 Analytics & Graphs
#### 1. Added drawings to the graph
#### 2. Implemented support for multiple links between actors
#### 3. Enhanced linking for expanded actors
#### 4. Implemented custom period selection in dashboard settings
#### 5. Implemented dynamic trend line for accounts on dashboards
#### 6. Updated default date and time logic during event creation
#### 7. Added support for rolling back actor version
#### 8. Improved statistics for layer edges
#### 9. Improved tooltip placement on graphs
#### 10. Implemented graph file export to Git
#### 11. Implemented structuring of layer actor accounts
#### 12. Added system accounts for graph actors
#### 13. Implemented screen sharing radar

### 🧩 Simulator & Widget
#### 1. Added tooltips to menu buttons in the events description section
#### 2. Improved file preview behavior in Simulator widget
#### 3. Optimized script preloading in chat widget
#### 4. Enabled adding images from clipboard into the chat widget
#### 5. Unified BBCode rendering between Simulator and Admin
#### 6. Added "Minimize Chat" button to the widget
#### 7. Fixed scroll-to-bottom button in chat widget
#### 8. Fixed Simulator chat losing user access after state or actor changes
#### 9. Improved state alignment and coordinate accuracy on graph
#### 10. Fixed text actor not copying using lasso
#### 11. Implemented support for AWS transcribe in meet-agent
#### 12. Improved Simulator zoom scaling during screen sharing
#### 13. Implemented support for multiple edges between two actors
#### 14. Added fullscreen mode for expanded layer
#### 15. Implemented chat interactions in front-end

### 💬 SIP / Calls
#### 1. Added support for reactions (emojis)
#### 2. Fixed SIP screen showing wrong profile on collapsed sharing
#### 3. Fixed SIP callback handling across tabs
#### 4. Improved switching between video call modes during screen sharing
#### 5. Added ability to remove Redis KEYS command
#### 6. Added detection for connected_from = mobile in participants
#### 7. Fixed issue with duplicated emoji reactions on shared screen
#### 8. Enabled bidirectional navigation between event description and comments
#### 9. Fixed SIP issue with empty screen after stopping sharing

### 🛠 UI/UX Improvements
#### 1. Added drag & drop support for widgets
#### 2. Added tooltips to event section buttons
#### 3. Removed star icon from table headers for better UX
#### 4. Added empty state indicator in graphs section
#### 5. Improved dropdown alignment relative to input fields
#### 6. Fixed multilayer window jumps on graphs
#### 7. Synchronized automatic dashboard resize on graphs
#### 8. Fixed actor color change issue on dashboard refresh
#### 9. Improved error handling when Redis cluster fails
#### 10. Fixed tooltip overlapping sound icon
#### 11. Fixed issues with shared graph not opening from Event tab

### 🐞 Bug Fixes
#### 1. Fixed actor owner losing access after moving actor/state
#### 2. Fixed actor button visibility only at the bottom of dashboard element
#### 3. Fixed events not showing when navigating PDF with arrows
#### 4. Fixed incorrect total display on dashboard for custom date range
#### 5. Fixed tag search with backspace in event/reactions
#### 6. Fixed Safari issue: blue highlight not disappearing on new message
#### 7. Fixed inability to create new link when multiple already exist
#### 8. Fixed quote breaks when referencing code blocks
#### 9. Fixed error on dashboard actor graph not showing

### 🧪 API & System
#### 1. Updated API method DELETE for attachments/files
#### 2. Implemented nginx config isolation to fix POST routing issue
#### 3. Enabled readonly mode for actor or form via API
#### 4. Enabled real-time transactions based on actor and state valency
#### 5. Split livestream into internal tabs for meetings/rooms
#### 6. Supported multiple hosts (moderators) during a call

## [0.3.50] - 2025-05-15
### Helm changes
- Applications versions:
  - server - 5.110.4
  - frontend - 5.110.1
  - realtime - 3.3.3
  - control-tasks - 2.52.4
  - widget - v1.57.0
- Added ability to configure Redis pool settings (max, idle, min) for server and realtime components through global values.yaml
- Added support for Redis Cluster mode in server, realtime, and control-tasks components

## [0.3.49] - 2025-04-23
### Helm changes
- Applications versions:
  - server - 5.110.3
  - frontend - 5.110.1
  - realtime - 3.2.0
  - control-tasks - 2.52.0
  - widget - v1.57.0
- Added ScyllaDB cleaner configuration to control-tasks for automatic database maintenance

### Improvements / New Features

#### 1. Added text support in graphs and improved actor selection.
#### 2. Voice playback for events and comments (Text-to-Speech).
#### 3. Real-time call transcription.
#### 4. Ability to preview TXT files directly in Simulator.
#### 5. Added description field to form settings and improved event metadata editing.
#### 6. Carousel scrolling and keyboard navigation enhancements in graph scripts and snippets.
#### 7. Push notifications supported (including Firebase).
#### 8. New event description copying and fullscreen script display.
#### 9. Cross-domain file download support.
#### 10. Dynamic transcription language selection in Meet-agent.

### UI/UX Improvements

#### 1. Redesigned UI for Actor Bag, Graphs, and Events.
#### 2. Improved emoji rendering and modal UI visuals.
#### 3. Optimized background effects and removed video mirroring during calls.
#### 4. Updated actor drag logic and improved scroll experience in large transcriptions.
#### 5. Enhanced mobile UI for device selection and custom bar interactions.

### Behavior & Performance Upgrades

#### 1. Better control over callback/notification behavior during calls.
#### 2. Accurate dashboard filtering and improved stream stability.
#### 3. Event widgets and actor avatars display more reliably.
#### 4. Optimized workspace synchronization and dashboard updates.

### Bug Fixes

#### 1. Fixed issues with chat scroll, transcription visibility, and emoji display.
#### 2. Resolved graph load errors, broken links, and actor filtering bugs.
#### 3. Corrected visual glitches in volume popups and form field errors.
#### 4. Addressed sorting inconsistencies in streams and improved event title updates.



## [0.3.49] - 2025-04-02
### Helm changes
- Applications versions:
  - server - 5.XXX.X
  - frontend - 5.XXX.X
  - realtime - 3.2.0
  - control-tasks - 2.XX.X
  - widget - v1.XX.X
- Fix rbac for `realtime`
- Security patch for the X-Real-IP header
- Update `realtime` config - implement `ScyllaDB` support.
- Update `main` and `redis` dashbords.
- Add `actors_cleaner` configuration to `control-tasks` subchart.


## [0.3.48] - 2025-03-12
### Helm changes
- Applications versions:
  - server - 5.104.0
  - frontend - 5.104.0
  - realtime - 3.1.0
  - control-tasks - 2.49.0
  - widget - v1.53.0

### Improvements / New Features

#### 1. Expanded functionality for sound management.
#### 2. Implemented cross cursor function.
#### 3. Enabled selection of cell sets and actor insertion into the selected area.
#### 4. Added prompt for participants to enable the microphone in an active call.
#### 5. Added a meeting flag for automatic notifications and callbacks.
#### 6. Implemented file upload progress tracking.
#### 7. Added the "Graph" tab to the event.
#### 8. Implemented forced room closure, mute/unmute users, and moderator management.
#### 9. Added popup for mute/unmute users and moderator management.
#### 10. Adjusted UI for actor creation on first entry and fullscreen mode.
#### 11. Expanded meeting functionality by adding comments.
#### 12. Enabled overriding the operator's name displayed to the client in the chat widget.
#### 13. Enhanced graph interaction mechanics.
#### 14. Fixed incorrect inheritance of forms and accounts in Graph/Layer/State.
#### 15. Implemented call recording management.
#### 16. Created an AI agent actor with customization capabilities within each workspace.
#### 17. Enhanced line dashboard metrics display.
#### 18. Added zooming capability for expanded sharing in calls.
#### 19. Adjusted display behavior when expanding a user in a call.
#### 20. Fixed border shift during move or zoom.
#### 21. Fixed callback synchronization across tabs when creating a regular meeting.
#### 22. Added query parameters to control the visibility of each element in full-screen event mode.
#### 23. Implemented meeting volume control management.
#### 24. Enabled support for callbacks in the dashboard widget.
#### 25. Improved the signal indicator during calls.
#### 26. Defined interface requirements for meeting status display.
#### 27. Removed duplicate system account folders and transactions.
#### 28. Implemented a notification system and callback for calls from different workspaces.
#### 29. Added a system filter "System" to the actor bag.
#### 30. Implemented screen sharing with audio for any window.
#### 31. Disabled the "Connection error / Connection restored" notification in the widget.
#### 32. Allowed editing of all system layers in the graph
#### 33. Added dashboard legend
#### 34. Added System Stream Live in Events
#### 35. Redesigned Meeting Menu

### Smart Forms

#### 1. Enabled support for LESS style formatting in the smart forms editor.
#### 2. Adjusted default indentation in the script CSS editor between autoformat and editor.
#### 3. Added a mode for working with the list of events without opening event details.


## [0.3.47] - 2025-02-05
### Helm changes
- Applications versions:
  - server - 5.99.1
  - frontend - 5.99.1
  - realtime - 3.0.11
  - control-tasks - 2.46.0
  - widget - v1.50.0
- Add `startupProbe` for frontend deployment
- Add `lifecycle.preStop` for frontend deployment
- Set `worker_processes auto;` in nginx.conf
- Add `use epoll;` in nginx.conf
- Add parameters for future CDN usage.
- Add TTL for Redis data, if need - set parameter in `.global.control.redisTTL` in seconds. Minimal `1` (default `30`)

### Improvements / New Features

#### 1. Enabled adding not only accounts but also `actorsFilters` to the dashboard. This allows for comparing filter results without creating accounts and transactions in advance.
#### 2. Updated the color palette for actor states.
#### 3. Added TTL support for the API: API Documentation https://doc.simulator.company/#operation/uploadFile
#### 4. Introduced a coordinate grid inside cells on the graph.
#### 5. Added folder functionality for all actor sections.
#### 6. Implemented zoom in/out limits on the graph.
#### 7. Enhanced the Import (reuse) functionality.
#### 8. Added offset/limit support for public APIs:
- Get Actor Links https://doc.simulator.company/#operation/getActorLinks
- Get Linked Actors https://doc.simulator.company/#operation/getLinkedActors
#### 9. Improved the display of custom bars across different screen sizes.
#### 10. Added CDN support for files in the Simulator.
#### 11. Redesigned all contextual menus, including adding icons.
#### 12. Introduced a system layer on the graph: Legend.
#### 13. Developed a Public API for bulk deletion: `DELETE actors/bulk/actors_link`.
#### 14. Added group call functionality in the Simulator, including call recording.
#### 15. Enabled actor titles to display in two lines if they don't fit in one.
#### 16. In Accounts Templates, added JSON-like settings for text fields. This allows users to edit actors using a JSON editor for convenient free JSON editing. Additionally, JSON fields will now display in a formatted manner when viewing an actor.
#### 17. In Accounts Templates, added static date settings for calendar fields. When used, the selected date in the calendar will be recorded with timeZone: 0.
#### 18. Increased the input field size to 8 rows.
#### 19. For Split Mode, enabled line wrapping across all hotkeys + Shift.
#### 20. Improved the UI of the Transfers form
#### 21. Added the ability to specify custom period settings on dashboards
#### 22. Move Actor History to the History Tab
#### 23. Added the ability to rename actor attachments and made a public API for this
#### 24. Added automatic call transcription
#### 25. Implemented System Account Total edges
#### 26. Added Graph Full-screen mode
#### 27. Created a public method for renaming account_names
#### 28. Added a call duration timer
#### 29. Implemented highlighting of the active meeting tab during a call
#### 30. Enabled automatic focus on the screen of the user who started screen sharing during a call
#### 31. Added Speaker Settings in calls
#### 32. Added the ability to switch between events using the Tab key in Split mode
#### 33. Implemented the Hidden Reactions feature in events

### Smart Forms:

#### 1. Added tooltip support to the select component.
#### 2. Introduced a new component: edit of type colorPicker – Documentation https://doc.simulator.company/cdu#tag/edit.
#### 3. Renamed the Scripts section to Smart Forms and added Smart Form templates for creation.
#### 4. Fixed an issue in the `table(file)` component when closing the file preview with the Esc key.
#### 5. Optimized the `table(radio)` component with the clickable flag enabled for table rows.
#### 6. Added a `max limit` setting for the multiselect component.
#### 7. Implemented dynamic resizing of the iframe based on the dynamic form

### Widget:

#### 1. Created a command to get the actorId of the current chat in the widget:

    {{ctrl('webWidget', 'onStart', { actorId: `${actorId}`, callback: function (actorId, {eventActor, widgetActor}) { // Do stuff }
    ,
    });}}

#### 2. Added the resetContext command.
#### 3. Added a property to the Widget form: the ability to send files through the widget


## [0.3.46] - 2025-01-15 (Unreleased!)
### Helm changes
- Applications versions:
    - server - 5.96.1
    - frontend - 5.96.1
    - realtime - 3.0.10
    - control-tasks - 2.44.0
    - widget - v1.49.0
- Add `startupProbe` for frontend deployment
- Add `lifecycle.preStop` for frontend deployment
- Set `worker_processes auto;` in nginx.conf
- Add `use epoll;` in nginx.conf
- Add parameters for future CDN usage.
- Add TTL for Redis data, if need - set parameter in `.global.control.redisTTL` in seconds. Minimal `1` (default `30`)

### Improvements / New Features

#### 1. Enabled adding not only accounts but also `actorsFilters` to the dashboard. This allows for comparing filter results without creating accounts and transactions in advance.
#### 2. Updated the color palette for actor states.
#### 3. Added TTL support for the API: API Documentation https://doc.simulator.company/#operation/uploadFile
#### 4. Introduced a coordinate grid inside cells on the graph.
#### 5. Added folder functionality for all actor sections.
#### 6. Implemented zoom in/out limits on the graph.
#### 7. Enhanced the Import (reuse) functionality.
#### 8. Added offset/limit support for public APIs:
  - Get Actor Links https://doc.simulator.company/#operation/getActorLinks
  - Get Linked Actors https://doc.simulator.company/#operation/getLinkedActors
#### 9. Improved the display of custom bars across different screen sizes.
#### 10. Added CDN support for files in the Simulator.
#### 11. Redesigned all contextual menus, including adding icons.
#### 12. Introduced a system layer on the graph: Legend.
#### 13. Developed a Public API for bulk deletion: `DELETE actors/bulk/actors_link`.
#### 14. Added group call functionality in the Simulator, including call recording.
#### 15. Enabled actor titles to display in two lines if they don't fit in one.
#### 16. In Accounts Templates, added JSON-like settings for text fields. This allows users to edit actors using a JSON editor for convenient free JSON editing. Additionally, JSON fields will now display in a formatted manner when viewing an actor.
#### 17. In Accounts Templates, added static date settings for calendar fields. When used, the selected date in the calendar will be recorded with timeZone: 0.
#### 18. Increased the input field size to 8 rows.
#### 19. For Split Mode, enabled line wrapping across all hotkeys + Shift.

### Smart Forms:

#### 1. Added tooltip support to the select component.
#### 2. Introduced a new component: edit of type colorPicker – Documentation https://doc.simulator.company/cdu#tag/edit.
#### 3. Renamed the Scripts section to Smart Forms and added Smart Form templates for creation.
#### 4. Fixed an issue in the `table(file)` component when closing the file preview with the Esc key.
#### 5. Optimized the `table(radio)` component with the clickable flag enabled for table rows.
#### 6. Added a `max limit` setting for the multiselect component.

### Widget:

#### 1. Created a command to get the actorId of the current chat in the widget:

    {{ctrl('webWidget', 'onStart', { actorId: `${actorId}`, callback: function (actorId, {eventActor, widgetActor}) { // Do stuff }
    ,
    });}}

#### 2. Added the resetContext command.



## [0.3.45] - 2024-12-23
### Helm changes
- Applications versions:
    - server - 5.93.0
    - frontend - 5.93.1
    - realtime - 3.0.10
    - control-tasks - 2.43.0
    - widget - v1.48.0
- Add `startupProbe` for frontend deployment
- Add `lifecycle.preStop` for frontend deployment
- Set `worker_processes auto;` in nginx.conf
- Add `use epoll;` in nginx.conf
- Add parameters for future CDN usage.
- Add TTL for Redis data, if need - set parameter in `.global.control.redisTTL` in seconds. Minimal `1` (default `30`)

## [0.3.44] - 2024-11-20
### Helm changes
- Applications versions:
    - server - 5.90.0
    - frontend - 5.90.0
    - realtime - 3.0.10
    - control-tasks - 2.40.0
    - widget - v1.46.0
- Update local ScyllaDB up to 6.2 version.
- Add headers for SIP calls
- Add init Wait containers for PostgreSQL extensions

### Improvements / New Features

#### 1. Opened system layers for each graph. Currently empty.
#### 2. Started showing traces on the graph during copy and paste on the same layer.
#### 3. Implemented different cursors on the graph depending on the cursor's position and its interaction with other elements on the graph.
#### 4. Improved the calendar component.
#### 5. Refined traces on the graph, now undo/redo can be used in certain cases.
#### 6. Optimized the loading of actors with a large number of connections.
#### 7. Enhanced the event UI in full-screen mode for cases where an event needs to be embedded as an iframe in other interfaces.
#### 8. Added pagination to the Accounts section when displaying search results.
#### 9. Implemented the first version of anisotropy on graphs.
#### 10. Made the anonymous user in the Owner field of the event non-clickable.
#### 11. Added limit/offset in the getAccessInfo API.
#### 12. Changed the placement of the notification counter bubble in the event list.
#### 13. Enabled the ability to launch custom bars in frozen events.
#### 14. Removed the default option "Export Corezoid entities" when exporting a .graph file.
#### 15. Changed the actor's outline color on graphs.
#### 16. Redesigned event search in split mode, now the event does not switch to full-screen mode.
#### 17. Improved the use of the query parameter `query search_true|false` when embedding events as an iframe.
#### 18. Enhanced import/export:
   - Enabled the use of import strategy: reuse/replace/error.
   - Improved export/import of files embedded in an actor. Now, a new file is created, and the connection between the new file and the actor is maintained.
   - Fixed errors.
#### 19. Added support for P2P calls in Simulator. To start a call, hover over any user's profile and click the "Call" button.
#### 20. Enabled adding images to the graph via drag & drop.
#### 21. Automatic creation of "ref" for filter actors and forms.
#### 22. Performed FPS optimization in the graph editor.
#### 23. Enabled actor bag selection in the form editor.
#### 24. Redesigned the dashboard editing form.
#### 25. Added an event to the API key webhook URL when a form is created/edited.
#### 26. Prevented system accounts from being exported during export.
#### 27. Added a default form for creating actors on a layer.
#### 28. Introduced an "Expand" functionality for dashboards.
#### 29. Implemented a user list display showing users working on the same graph layer simultaneously.

### Scripts:
#### 1. Added the ability to specify `styleClass` globally for the page.
#### 2. Created a command to close a custom bar from Corezoid. https://doc.simulator.company/#operation/realtimeInterface -> scripts.toggle
#### 3. In the stepper component, enabled the ability to apply visibility for options.
#### 4. Added spellCheck in `edit - multiline`.
#### 5. Added the `submitOnEnter` property for the edit component.
#### 6. Improved the file component, allowing video file previews.
#### 7. Added zoom in/zoom out for pdf and doc files embedded in the carousel component.
#### 8. Made the title in the file component optional.
#### 9. Removed the `submitOnChange` trigger when using code 205 + viewModel.
#### 10. Added value updates forwarding into widget iframes.
#### 11. Added a footer to all scripts: "Powered by Simulator.Company".
#### 12. Added a `trimWhitespaces` field for components: edit, select, and multiselect.

### Widget:
#### 1. Implemented typing indicators for conversations:
   - for the operator in split mode event,
   - for the client in the chat widget.
#### 2. Added the option to remove the initial window from the widget, specifically the "Continue as anonymous" functionality.
#### 3. Enabled resizing of the widget.


## [0.3.43] - 2024-09-11
### Helm changes
- Applications versions:
    - server - 5.80.0
    - frontend - 5.80.1
    - realtime - 3.0.10
    - control-tasks - 2.36.2
    - widget - v1.41.2
- Added fix location in frontend subschart

### Improvements / New Features

#### 1. Added the logical OR operator to the actor filters API and the actor filters interface.
#### 2. Redesigned the display of reactions.
#### 3. Now, the comment from the transfer is passed to the corresponding transactions.
#### 4. Allowed extending event panels in split mode to a 15-85 proportion.
#### 5. Added the ability to filter by parameters in transaction data.
#### 6. Created an API for setting the status of reactions to "read".
#### 7. Added traces on the graph (actor movement history).
#### 8. Added support for filters in the API `Get actor by systemObjId`.
#### 9. Now showing the full name of the actor when hovering over the name.
#### 10. Added new query parameters to manage the Events section:
#### 11. Added `manageUI=search_false` (default is true).
#### 12. Added a separate `eventDoubleClick` (default is true).
#### 13. Created a new API to replace "Anonymous #" with another name.
#### 14. Now, comments from transfers are inherited in the corresponding transactions.
#### 15. Improved and enhanced the display of reactions in split mode.

### Scripts
#### 1. For the `button(options)` component, allow the action: logout.
#### 2. Added support for `submitOnScroll` for the `table` component.


## [0.3.42] - 2024-08-21
### Helm changes
- Applications versions:
    - server - 5.77.2
    - frontend - 5.77.0
    - realtime - 3.0.8
    - control-tasks - 2.36.0
    - widget - v1.40.0

### Improvements / New Features

#### 1. Updated the "Attachments" section for actors. Now, files are categorized into those directly attached to the actor and those added through the actor's reactions.
#### 2. Created an API for generating zip archives from files in the Simulator.
#### 3. Now, when a client follows a direct link to a script, the registration/authentication page will display the script's title and logo, making it clearer to the client where they are authenticating.
#### 4. Made the public API method `realtime/interface` available for managing event focus.
#### 5. Actors Bag: Added "Show more/Show less" in custom columns for displaying a large number of nested actors.
#### 6. Added the ability to download all files in one archive in the actor's "Attachments" section.
#### 7. For `sim.simulator.company`, emails about new events and reactions will now be sent even if the user’s event access is granted through a group.
#### 8. Created an API for filtering actors based on the user with whom the actor is shared.

### Scripts

#### 1. Added the `extra.mirrored` parameter to the `upload webcam` component (`https://doc.simulator.company/cdu#tag/upload`). Default is `false`.
#### 2. Now, when using the button with `action: logout`, error notifications about the user not being authenticated will no longer be shown.
#### 3. Fixed the functionality of the Twilio widget.
#### 4. Implemented custom bars functionality, allowing users to add selected scripts to the comment input panel for quick launching as widgets.

### Widget

#### 1. Added the ability to manage the sending of the "joined conversation" reaction to the client widget. This is configurable in the actor widget.
#### 2. Added the ability to style reactions sent from an API key in the widget.
#### 3. (See: `https://doc.simulator.company/#operation/createReaction`)
#### 4. Added the `extra.commentStyleType = primary | secondary | text` field.
#### 5. The reaction will be styled only in the widget. Inside the Simulator, it will remain a standard reaction.


## [0.3.41] - 2024-07-31
### Helm changes
- Applications versions:
    - server - 5.74.0
    - frontend - 5.74.0
    - realtime - 3.0.8
    - control-tasks - 2.33.1
    - widget - v1.37.0
- Update images url - set `{{ .Values.global.imageRegistry }}` for domain registry.
- Added new imageRegistry Hub in values.yaml

### Improvements / New Features

#### 1. Event Calendar. Added the ability to focus events for the component in CDU.
#### 2. Implemented the ability to create actors inside states on graphs.
#### 3. Improved snippets. Now, if an attachment is added to an actor-snippet, this attachment will automatically be pulled into the message when using the snippet.
#### 4. Ratings left in events are recorded as transactions on the corresponding account in the actor event.
#### 5. Added the ability to copy field_key on the actor card.
#### 6. Now all actor reactions are recorded as transactions on the corresponding actor accounts.
#### 7. Removed the API method GET /accounts/value/:accountId.
#### 8. Increased the size of REF transactions to 500 characters.
#### 9. Added copy chip to accounts in the actor panel.
#### 10. Implemented the ability to hide the delete button on reactions. Control is done through a query parameter.
#### 11. Added support for event colors. Now, if an actor-event has a specified color parameter, the event in the general feed will be colored accordingly.
#### 12. Implemented a mechanism for opening event details without a list, controlled via a query parameter.
#### 13. User login is displayed when searching for users to grant access rights.
#### 14. Added default limit in API GET invites: 20.
#### 15. Synchronized workspace dropdown list in Simulator and Account interfaces.
#### 16. Added changes to the Single account user field in the actor change history.
#### 17. Implemented positioning of states on the same plane.
#### 18. Transactions export. Added 2 fields in the export file: originalDateFormatted and createdAtFormatted.
#### 19. System accounts are no longer displayed in the transfer creation form.
#### 20. Added a choice for users during export - whether to export users and their access rights.
#### 21. Implemented cell coordinates on the graph.
#### 22. Added ref to the actor change history.
#### 23. Increased the limit of accounts on one dashboard to 50.
#### 24. Started displaying access on the history page.
#### 25. Implemented display of transactions by roles (signer / executor / viewer) in actors.
#### 26. Added event highlighting on hover in the Events list in split view mode.
#### 27. Started displaying reaction send time in seconds on hover over the reaction.
#### 28. Event calendar. Added a get parameter to change the time display format in the calendar.
#### 29. Optimized loading of a large number of reactions in an event.
#### 30. Increased the limit of loading events in split mode to 20.

### Scripts:
#### 1. Added the ability to pass allow settings to the widget component.
#### 2. Widget component, updated the version of onfido with which the widget is integrated.

### Widget:
#### 1. Optimized widget loading, removed unnecessary requests.
#### 2. In the Meta info of the event, started displaying context if it's passed when starting the widget.
#### 3. Improved UI of the widget.


## [0.3.40] - 2024-06-19
### Helm changes
- Applications versions:
    - server - 5.69.0
    - frontend - 5.69.0
    - realtime - 3.0.7
    - control-tasks - 2.32.4
    - widget - v1.34.1
- Add Grafana dashboards
- Add `tolerations` for pods
- Add `redis-control` for control use only
- Add new location for zoom-oauth
```
{{- if .Values.global.control.zoom_auth }}
location /zoom-redirect-oauth {
    rewrite ^/zoom-redirect-oauth$ {{ .Values.global.control.zoom_auth.url }} permanent;
}
{{- end }}
```

### Improvements / New Features

#### 1. Implemented pagination functionality on the graph. This allows for partial loading of large graphs, only the part that is currently on the screen.
#### 2. Improved the display of event cards in the Event calendar.
#### 3. Automated the creation of connections between actors based on transactions on actors' account forms.
#### 4. Implemented state markup functionality on graphs.
#### 5. Added search functionality in the Account field in the transfer creation form.
#### 6. Removed the api `actors_filters/stream/:formId/:name`.
#### 7. Added the ability to pin states.
#### 8. Enabled building dashboards using the `originalDate` of transactions.
#### 9. Enhanced graph valency, now it is possible to create both parent and child connections.
#### 10. Extended the Bar dashboard type. It is now possible to display multiple actors by day.

### Scripts

#### 1. Enabled blocking the time picker in the Event calendar, which is embedded in scripts as an iframe.
#### 2. The script page now waits for the styles request to complete before loading.
#### 3. Enabled resizing of the event card in the calendar if the calendar is embedded in the script as an iframe.
#### 4. Added header and footer for one column grid: https://doc.simulator.company/cdu#tag/page
#### 5. For the Amazon Connect widget, added an Action to end the call.
#### 6. For the Amazon Connect widget, the call ends when the browser tab is closed.
#### 7. In the upload and signature components, proxied the `api.uploadUrl` for uploading files to an external resource instead of the Simulator.

### Widget

#### 1. Added support for context, which allows passing any chat information during the initialization of the widget.

---

## [0.3.39] - 2024-05-01
### Helm changes
- Applications versions:
    - server - 5.63.0
    - frontend - 5.63.0
    - realtime - 3.0.5
    - control-tasks - 2.32.0
    - widget - v1.32.0
- Changed access_log stdout in frontend and widget subcharts
- Refactor EFS settings in subcharts.
- Added support for working with s3 bucket. Example in values.yaml:
```
    filesStorage:
      type: "s3" # AWS S3 or AWS EFS
      region: "eu-west-1"
      bucket: "mw-dev-control-2-storage" # for AWS S3
      eventFiles: "/ebsmnt/attachments"
```

### Improvements / New Features

#### 0. Important! For the API GET /actors_accounts/actorID, we set the default limit to 30.
#### 1. Form editor - Accounts. Moved the Add account button to the top.
#### 2. Added documentation for analytical counters at https://doc.simulator.company/#tag/counters.
#### 3. Allowed multiple additions of the same parameter in the actorFilter creation interface.
#### 4. Improved the display of originalUser.nick in the event feed, last reaction.
#### 5. Created a transfer holding functionality https://doc.simulator.company/#operation/createTransfer.
#### 6. Developed an API for retrieving a transfer by ref.
#### 7. Created a calendar view mode for events. Also, added a separate path to embed the calendar in the widget component in Scripts.
#### 8. Removed the old implementation of string/actorId accounts.
#### 9. Changed the display of links in the graph from straight to curved.
#### 10. In the split mode of events, made external links non-clickable.
#### 11. Added a step to select a role when inviting a user in the manage access rules window.
#### 12. Increased the REF size of an actor to 3000 characters.
#### 13. Retained only the finance type of transfer.
#### 14. Added the ability to control the buttons available in the comment input window through query parameters.
#### 15. Made it possible to customize the order of stream arrangement.
#### 16. Changed the default time for creating events to the current time.
#### 17. In the make transaction window, added account sub-scrolling in the account list.
#### 18. Added a history of adding and removing accounts to the actor's change history.
#### 19. Developed an API to enable streaming for a specific group of users.

### Scripts:
#### 1. Fixed the operation of the forward/back navigation arrows in the browser.
#### 2. Integrated with Amazon Connect in the widget component.
#### 3. Enhanced the resolution when displaying PDFs.
#### 4. Supported bb-code in the title component of the button.
#### 5. Added the value attribute to the carousel component.
#### 6. Supported embed code.

### Widget:
#### 1. Changed/improved the logic for generating fingerprints in the widget and scripts.


## [0.3.38] - 2024-04-12
### Helm changes
- Applications versions:
    - server - 5.59.2
    - frontend - 5.59.1
    - realtime - 3.0.5
    - control-tasks - 2.29.0
    - widget - v1.28.1
- Add sub-chart for scyllaDB (support only one node, will be update in future)
- Attention! ScyllaDB moved to global.control block (view example in [values.yaml](./values.yaml#L124) )
- Switch to bitnami image for PgBouncer
- Code refactoring

### Improvements / New Features

Bug fixes/enhancements on the server


## [0.3.37] - 2024-04-04
### Helm changes
- Applications versions:
    - server - 5.59.1
    - frontend - 5.59.1
    - realtime - 3.0.5
    - control-tasks - 2.29.0
    - widget - v1.28.1

#### Attention! Please pay attention to the description in chart 0.3.36.

### Improvements / New Features

#### 1. In System accounts > Coordinates, transactions reflecting actor coordinate changes were implemented on the graph.
#### 2. Sorting by actor fields was added to the actors bag.
#### 3. In the Create transfer interface, the ability to make transfers from multiple senders to multiple recipients was added. Previously, only one sender was allowed.
#### 4. Real-time graph rendering was optimized.
#### 5. The ability to recalculate settlement balances was added.
#### 6. The API now allows filtering in actors_filters based on associated actors.

Scripts:
#### 1. Components upload and signature were refined, and the file upload protocol was changed to an external API.
#### 2. A mechanism for running public scripts under a different domain was implemented.
#### 3. Control over query parameters at the page configuration level and via send request with a 200 response code was enabled.
#### 4. Transition to another page via a 205 response code without reloading the entire page was implemented.


## [0.3.36] - 2024-03-28 (The chart was not released, will be included in 0.3.37)
### Helm changes
- Applications versions:
    - server - 5.58.1
    - frontend - 5.58.0
    - realtime - 3.0.5
    - control-tasks - 2.28.0
    - widget - v1.27.0
- added the ability to specify annotations on the ingress in values.yaml

### Improvements / New Features

#### 1. Added image resize to the short menu of actor-image on the graph.
#### 2. Implemented a public API to retrieve the form by formRef.
#### 3. Introduced a new type of dashboards - Line > Dynamics of balance changes.
#### 4. Enabled the ability to control the display of values in sections on dashboards. Previously, values were always displayed and couldn't be turned off.
#### 5. Added display of the Ref field in Actors bag and Forms.
#### 6. Enhanced image resize on the graph.
#### 7. Implemented the ability to view all graph connections with other actors and add new parent actors for this graph.
#### 8. Developed visualization for the dashboard loading process if the dashboard is not displayed instantly.
#### 9. Added extra for each field editable in the method https://doc.simulator.company/#operation/updateActor.
#### 10. Create API for multi-transfers

### Scripts:
#### 1. Added the ability to set changeRules for components carousel, select, radio, tab, multiselect, table, and stepper when responding to a send request. https://doc.simulator.company/cdu#operation/sendForm.
#### 2. Improved the OTP component - now the deletion of values from cells works correctly.


## [0.3.35] - 2024-02-21
### Helm changes
- Applications versions:
    - server - 5.53.3
    - frontend - 5.53.0
    - realtime - 3.0.4
    - control-tasks - 2.25.0
    - widget - v1.23.0

### Attention!!!
- **This version adds the required ScyllaDB component for the control_tasks application to work (The keyspace must be the same as the control_server)**
- **First, perform an update to Chart 0.3.34, only after that proceed with the update to 0.3.35 !**
- **Migration of transaction data slices from PostgreSQL to ScyllaDB from the latest migration checkpoint.**
- **Transfer of balance cache from Redis to Scylla. It will heavily impact account trees, dashboards, formulas, triggers. If there are large trees in the environment, there will be a risk of their recalculations and storing in ScyllaDB, which will impose a heavy load on PostgreSQL in this case.**

### Improvements / New Features

#### 1. Created an access graph for the actor.
#### 2. Migrated current snapshots of account balances from PostgreSQL to ScyllaDB.
#### 3. Transferred tree counters of accounts from Redis to ScyllaDB.
#### 4. Migration Documentation URL
   API: https://doc.simulator.company/
   Scripts: https://doc.simulator.company/cdu
#### 5. Removed the ability to delete transactions in the interface


## [0.3.34] - 2024-02-07
### Helm changes
- Applications versions:
    - server - 5.51.0
    - frontend - 5.51.1
    - realtime - 3.0.4
    - control-tasks - 2.24.0
    - widget - v1.21.0

### Attention!!!

- **First, perform an update to Chart 0.3.33, only after that proceed with the update to 0.3.34 !**
- **Migration of transaction data snapshots from PostgresQL to ScyllaDB. The lengthy migration of 65 million queries takes approximately ~4 hours.**
- **As there will be increased load on PostgresQL and the control server, it is preferable to conduct the migration outside of business hours.**

### Improvements / New Features

#### 1. The support of GET parameters in the Simulator URL has been implemented to manage the visibility of the Events page UI elements when in the switch view mode:
   - **plainMode**: true/false. If set to true, the split view on the Events page is forced regardless of user settings.
   - **focusMode**: true/false. Turns off the top panel and all the selected event tabs in the split view mode on the Events page.
   - **manageUI**. Allows to manage the following blocks:
     - **sidebar**
     - **streamsTabs**: true/false
     - **streamsControls**: true/false
     - **eventControls**: true/false
     - **eventInfo**: true/false
     - **eventTabs**: true/false is the list of tabs separated by «_», for example: chat_details_attachments.

You can manage the visibility of the following tabs: Details, Info, Chat, Shared, Attachments, Accounts, Events, Actors.

Inside the manageUI, elements are separated by «:», while keys and values are separated by «_», for example:

```
"manageUI=eventTabs_chat_details:eventInfo_false:eventControls_false"
// The eventInfo and eventControls are turned off, tabs are reduced to chat and details"focusMode=true&manageUI=eventTabs_chat_details:eventInfo_true:eventControls_true"
//The focusMode is used to turn off all elements except those allowed in the parametermanageUI "plainMode=true&focusMode=true&manageUI=sidebar_true"
// The split view mode is activated, and all the elements are turned off except the sidebar allowed in the manageUI"manageUI=eventTabs_false"
//All the tabs are turned off
```

**Note**: When using any of the mentioned GET parameters, the type: viewActor request type is sent to the API user webhook with access to the event. This info allows Corezoid processes to determine which event is in the user focus now.
This feature comes in handy when you embed the Events page as a [widget](https://doc.simulator.company/cdu#tag/widget) into Scripts.

#### 2. The My verse page on which you can quickly access your graph with main user resources and objects in the selected workspace has been updated.
#### 3. Work with dashboards has been improved
   You can add the same account with different incomeType parameters (debit,credit) to a dashboard: select the Income type checkbox in the Legend settings section of the dashboard settings menu.
   Resizing became more convenient: Only the side that you are dragging is being resized.
   The dashboard title was removed from the dashboard expanded view.
#### 4. Transaction filter API requests have been optimized to run much faster.
#### 5. The new [signature](https://doc.simulator.company/cdu#tag/signature) component was added. The component implements a whiteboard on which you can make a drawing and save it as an image. For example, you can use it to create a client signature.


## [0.3.33] - 2024-01-24
### Helm changes
- Applications versions:
    - server - 5.49.1
    - frontend - 5.49.0
    - realtime - 3.0.4
    - control-tasks - 2.23.0
    - widget - v1.19.0

### Attention!!!

- **First, perform an update to Chart 0.3.32, only after that proceed with the update to 0.3.33 !**
- **The migration of the 'transactions' table is very lengthy. If there are 100 million records, the migration may take approximately 72 hours.**
- **It is imperative to perform pg_repack on all partitions.**

### Improvements / New Features

#### 1. You can go to the needed transaction history by clicking the corresponding sector on the Dashboard. The transaction history opens as a list in a modal window.
#### 2. The sounds for the following actions have been updated:
   - Adding an actor to a graph
   - Creating a link (edge) between actors on a graph
   - Removing an actor from a graph
#### 3. Online Dashboards are updated if the Real-time option is selected in the Period by default dropdown list
#### 4. When sharing an object, you can see the list of recommended users that includes the users with whom you have shared your previous object.


## [0.3.32] - 2024-01-17
### Helm changes
- Applications versions:
    - server - 5.48.0
    - frontend - 5.48.0
    - realtime - 3.0.4
    - control-tasks - 2.23.0
    - widget - v1.19.0

### Attention!!!

- **This version adds the required ScyllaDB component for the control_server application to work (ScyllaDB must be installed on a separate server. For production environments, we recommend the ScyllaDB cluster)**
- **there will be 3 migrations 5.46.0, 5.47.0, 5.48.0**
- **migration 5.47.0 will have a long-term migration of the transfers table with batches, which should be completed after repack**

### Improvements / New Features

#### 1. When you create or edit a dashboard, you can select the default account and currency in the Account by default field of the Add chart dialog. After that, you need to select actors with the account-currency chosen pair in the Actor field to build a chart.
   Note. Default account availability for the selected actors
   If an actor you've selected has the chosen account-currency pair, it will have the account value displayed to the right of the Account field (1). If the selected actor doesn't have the chosen account-currency pair, the "i" info icon will be displayed to the right of the Account field (2), informing that you must select an actor with the account-currency pair set by default.

#### 2. The dashboard widget now has the Settings dropdown menu where you can select an interval and switch the account and account value type (amount or count of transactions), thus viewing the same dashboard for different accounts.
   Note. Settings for dashboards with no Account by default selected
   On the dashboards with no Account by default selected, the Settings menu allows selecting a time interval and switching between the amount and transaction count values.
   The Settings menu configuration does not affect the dashboard creation/editing menu configuration.
#### 3. The feature of creating dynamic dashboards based on actor filters was added. To create a dynamic dashboard, in the Dashboard type field of the Add chart dialog, select Dynamic by ActorFilters.
   After creating this dashboard type:
   - Select the specific filter you want to use to build your dashboard in the Select Actors Filters dropdown list.
   Note: The selected Actor Filter must have an account to build a dashboard.
   - Select the Top number that defines the number of top actor accounts from the filter range, which values will be displayed on the dashboard.
   You can't build a Line chart type with the Dynamic by ActorFilters dashboard type
#### 4. Now, you can add images and gifs anywhere in the text when editing an event or actor description, which makes editing big event descriptions easier. With that, the cursor maintains a correct position.
#### 5. API methods for getting account names were optimized.

#### 6. Improved readability of actors and connections on the graph:
   - Increased the size of actors on the graph
   - Enhanced the contrast of connections between actors
   - Added a background to the title of actors

#### 7. Scripts: Now, with each /get and /send request, a new parameter sessionData.fingerprint is included.
   The fingerprint is provided independently of the script authorization settings. This parameter can be used as a session ID.

#### 8. Enabled the ability to perform transfers on the graph.
   To initiate a transfer, hover over the connection between actors, and a "+" sign will appear.
   Click on the "+" sign, and in the transfer creation form, specify the amount and, if necessary, switch the sender and receiver.
   Transfers are executed based on the account selected in the layer settings.
   If any of the selected actors do not have an account, it will be automatically opened.
   If there are transfers between two actors added to the layer on the selected account, they are displayed as green arrows. The thicker the arrow, the larger the transfer amount. The amount is calculated relative to all transfers on this layer.

#### 9. Added support for the "filter" parameter in all GET methods for transactions.
   https://control.events/api.html#tag/transactions
   It is recommended to use it for response size optimization.

#### 10. Add new component ScyllaDB

#### 11. You can specify the default account-currency pair for a graph layer

#### 12. You can view a Line type Dashboard for any account in the actor panel of the Accounts tab by clicking the account menu icon and selecting the Show dashboard in the menu.

#### 13. The feature of saving a multilayer position on a graph has been added.


### Bugfix

In the scripts, fixed the redirect for the 302 code to the same page_id where the user is currently located. Now, such redirects work as expected.


## [0.3.31] - 2023-12-21
### Helm changes
- Applications versions:
    - server - 5.45.0
    - frontend - 5.45.1
    - realtime - 3.0.4
    - control-tasks - 2.21.0
    - widget - v1.17.0

### Improvements / New Features

#### 1. Implemented the capability to resize panels in the Events section in split mode.
#### 2. Updated the structure of the left-side menu.
#### 3. Optimization of access rights management.
#### 4. Fixed the real-time functionality in scripts.


## [0.3.30] - 2023-12-18
### Helm changes
- Applications versions:
    - server - 5.44.0
    - frontend - 5.44.1
    - realtime - 3.0.4
    - control-tasks - 2.20.0
    - widget - v1.16.0

### Improvements / New Features

#### 1. When clicking the push notification on a new reaction in an event with the Split view enabled on the Events page, the Split view remains, and the event with the new reaction becomes active.
#### 2. By using the API method actors_filter, you can filter actors by account balance
#### 3. All the GET API method accounts have the filter parameter. For example:
   filter=id,amount,incomeType … , where you have the list of comma-separated fields to receive for every account in response data
#### 4. With the new API Get account value info method, you can get the details of actors listed on the balance of the Actor ID account in one request
#### 5. On the dashboard, you can add up to 30 accounts.
#### 6. By using the API Filter actors by form method, you can sort actors by any field: the request gets the orderByKey field where you have to enter the key to make a sorting. For more information, go to [Filters actors](https://control.events/api.html#operation/filterActors)
#### 7. The redesigned transfer details page allows you to see the details of changes against text and actor ID accounts that occurred within a transfer.
#### 8. On Dashboard charts, you can see the values for each part.
#### 9. The display of the Events page and all your events’ details are a better fit for your mobile device browsers.
#### 10. Localization support was added. In the locale file, you can configure your localization

```
{
 "legacy": "Зворотня сумісність",
 "label": {
   "en": "Hello page",
   "uk": "Привіт сторінка"
 }
}
```

Where: uk and en are the keys with any value; you can have any number of such keys.The old keys remain operable as before.To use a particular localization language, you need to send the language parameter together with the language value from Corezoid in response to the /get request. For more information, go to Get page https://control.events/script.html#tag/get-page  and Locale.
#### 11. The protocol for working with widget commands from scripts that run in the widget has been changed:

```
{
"data": {
    "ctrl": [
        {
            "namespace": "webWidget",
            "method": "close"
        }
    ]
},
"code": 200
}
```

#### 12. In the Actor filter, you can filter actors by account balance:
   Select an account and enter the needed values to the Balance from and Balance to fields.
   (Optional) Select the needed sorting in the Sort by dropdown list.
   As a result, you can see the list of actors with the Account-Currency column displaying the selected account balances for actors.
#### 13. In the Edit Chart dialog, you can:
   Customize the colors for your chart by entering the needed color codes.
   Regenerate all colors by clicking the refresh icon next to the Color field to set random colors for each part of your chart.
   Note: The Use actors colors option has been removed.
#### 14. The calculation of balances in account trees has been optimized.
#### 15. Enabled the ability to embed events into scripts without unnecessary components.

###  Scripts

#### 1. You can use the mapping functionality when importing scripts: If the file that you are importing has at least one script, when mapping, the Corezoid credentials tab appears where you can specify new corresponding credentials for each script. This feature simplifies the import of scripts and makes it possible to use them immediately after the import is complete.
#### 2. The following components have the context menu:
   Button: options are described in extra.options.
   For more information, go to [Button](https://control.events/script.html#tag/button).
   Table: options are described in body[].options[].button.extra.options.
   For more information, go to [Table](https://control.events/script.html#tag/table).

   More information:
   https://doc.corezoid.com/docs/simulator-541
   https://doc.corezoid.com/docs/simulator-542
   https://doc.corezoid.com/docs/simulator-543
   https://doc.corezoid.com/docs/simulator-544


## [0.3.29] - 2023-11-16
### Helm changes
- Parameters in applications configs are moved to deployment via env, transmitted through secrets
- Optimization of nginx config and image reduction
- Added additional settings and ingress for moving from one domain to another
- Applications versions:
    - server - 5.40.1
    - frontend - 5.40.0
    - realtime - 3.0.4
    - control-tasks - 2.18.0
    - widget - v1.13.0

### Improvements / New Features

#### 1. The following two new API methods were added:
   https://control.events/api.html#operation/getAccountBulkRefs
   https://control.events/api.html#operation/getActorByObjId
#### 2. You can copy an attached file URL in the actor’s Attachments tab.
#### 3. In the Constructor tab of the actor’s form, you can configure the Autocomplete search (Yes/No) field in the Dropdown fields.
#### 4. Now, you don’t have to click Save to save the Actor’s description changes as they are saved automatically.
#### 5. You can use the new Line type for dashboards that shows the dynamics of transactions (amount and number) of selected accounts.
#### 6. The Total transfer type has been added to the Make transfer form and is made available for the Numeric account type. For the String and Account ID account types, use the Debit and Credit types. When making a transfer with the Total type selected:
   A positive debit transaction is made against the actor account selected in the Actor from field.
   A positive credit transaction is made against the actor account selected in the Actor to field.
   Note: When you select the Total type in the Actor from line, the Type field in the Actor to line gets disabled.
#### 7. On the Events page:
   - You now have the counter of the number of unread messages in the chat list on the open Conversation panel and in your chats where you need to scroll to see new messages.
   - To send a message in a chat, you have a new option to send a message in a chat by pressing Enter on your keyboard.
   - The events are not grouped by the View and Freeze user reactions anymore.
#### 8. In the form constructor, you can collapse a large list of fields with the manual options source.
#### 9. You can visualize connections between actors based on their transfer history. To view these connections, simply add actors to the layer and in the upper-right corner, select the account-currency pair:
   - The direction of the arrow shows the transfer source and recipient.
   - The captions on the arrow displays the total amount and number of transfers made.
   - The arrow thickness depends on the total transfers amount.
#### 10. In the actor’s change history, you can:
   - Quickly switch between the history periods by clicking the arrows next to the period
   - View the correct representation of changes when the actor’s data type is JSON
#### 11. On the dashboards:
   - You can specify the Y-Axis label for the Bar and Line charts in the Edit Chart form.
   - You can specify the number rounding method (decimal positions after comma) in the settings of the account-currency pair.
   - When resizing, the chart fits completely into the selected frame displaying the full legend, without the need to scroll and crop.
#### 12. For actors-images, a title is no longer displayed on a graph, only an image.
#### 13. For the Create transfer API method, the finance type has been added:
   - All the accounts with the finance from must be debit.
   - All the accounts with the finance to must be credit.
   - The amount must be positive for all accounts.
For more information, go to Create transfer.
#### 14. The Create transaction method has been improved: the addValues and delValues parameters have been added to the String and Actor ID account types. For more information, go to Create transaction.
#### 15. Account trees and formula calculations are now performed asynchronously, and the derived balances are stored in the database.
This improvement reduces system load when handling account balances generated by a tree or formula, enabling smoother utilization of these accounts on dashboards
#### 16. The selection of an account-currency pair on graph layers was simplified by implementing a unified component that combines account and currency selection into one operation.
#### 17. Now all drop-down lists in the actor structure have an additional option to delete values, which provides more flexibility and data management control.
#### 18. The Export & Import functionality has been improved:
   - If the Export accounts with transactions and transfers checkbox is not selected, the accounts are exported and imported with 0 balance correspondingly.
   - The import of TransactionFilters and Dashboards actors has been refined, replacing the account-currency pairs with new ones during the import.

###  Scripts
#### 1. In the Widgets form, you have two new fields: Start and Final. If the scripts are selected in the actor’s widget settings:
   - The Start script is launched automatically when the dialogue starts.
   - The Final script is launched automatically when the dialogue is closed.
#### 2. You can set the modal window size by using styles
#### 3. You can load faster script pages that don’t have dynamic content without sending a request to Corezoid: Right-click the needed page, and then select Make static page. The static pages are marked with the S letter
#### 4. You can use styles for the calendar component and table elements. For more information, go to Style.
#### 5. For the public API, baseURL has been changed: https://api.simulator.company/v/1.0. Though the old baseURL will be supported for some time, we recommend changing the current baseUrl with the new one in your Processes as soon as possible.
Note: This does not affect the clients who use In-House Simulator.Company versions.
#### 6. For the sidebar component, the Skill bar type has been added. For more information, go to Slider.

### Fixed Issues
#### 1. Adding two variables in one key via the viewModel method failed: Now, you can use the "value": "{{amount currency"}} template to add two variables in one key.
#### 2. Calendar component: You can easily select the period in the calendar component throughout the system.
#### 3. Automatic snippet search: When entering first name characters in the Comment field, the list of snippets with corresponding names appears.
#### 4. Push notifications on new events and reactions within events have been improved in the browser. Notifications now have a consistent display, providing a universal look for both push notifications and internal notifications.
#### 5. The handling of user and actor tags in actor descriptions and reactions has been optimized.

### More information:
https://doc.corezoid.com/docs/simulator-537
https://doc.corezoid.com/docs/simulator-538
https://doc.corezoid.com/docs/simulator-539
https://doc.corezoid.com/docs/simulator-540


## [0.3.28] - 2023-10-19
### Helm changes
- Parameters in applications configs are moved to deployment via env, transmitted through secrets
- Optimization of nginx config and image reduction
- Added additional settings and ingress for moving from one domain to another
- Applications versions:
    - server - 5.36.0
    - frontend - 5.36.0
    - realtime - 3.0.4
    - control-tasks - 2.16.0
    - widget - v1.9.0

### Improvements

#### 1. The visualization of an actor's history was improved
#### 2. You can open the Events menu without using the left sidebar: Add the ?hideSidebar=true appendix to the event URL.
#### 3. In the Preview mode of the Actors Card constructor, you can change the card opacity.
#### 4. You can collapse and expand the dashboard actor on the graph.
#### 5. YouTube Integration: Now, when an actor description or reaction text contains a link to a YouTube video, you'll see a YouTube video preview widget and will be able to launch the video directly from the platform.
#### 6. In the Events split view mode, the Info and Details tabs have been merged into the Details tab with the Chat tab moved to the first position in the details window.
#### 7. The Get list of transactions by account id method was added to the API documentation
#### 8. Full-text search for actors has been optimized and works faster now.
#### 9. Requests for granting and receiving access permissions are sent faster now.
#### 10. On the Transactions page, you can export transactions as .csv and .xls files. When clicking Export, the export of all transactions that fully match the specified filter in the Transactions section starts.
#### 11. On the Events page, you can receive sound and push notifications that you can configure in Notifications of the Settings section.
#### 12. You can add reactions to actors within a third-party system, enhancing your engagement and interaction capabilities
#### 13. You can filter events by:
- Multiple owners simultaneously
- To Do and To Sign categories
#### 14. When creating a transaction against a text or actor ID account, the transaction value is now sent to the user's API webhook.
#### 15. For the updateActor event type, the user's API webhook will now receive the additional diff field with the change object.
#### 16. The Import & Export feature has been upgraded: Now, all types of connections are exported and imported along with the actor, making data management even more comprehensive.

### Scripts
#### 1. You can embed dashboards into scripts using the widget component. `extra.widgetUrl` must be formed this way: `{{{simulatorEnvUrl}/dashboard/{accId}/view/{actorId}}}`, where:
##### a. `simulatorEnvUrl` is your Simulator’s URL (for example, https://admin.control.events).
##### b. `accId` is your Workspace ID.
##### c. `actorId` is your dashboard actor ID.
#### 2. Use the modalHeader array for modal type sections. If the array isn't empty, the standard modal close cross won't be displayed, allowing you to customize the modal header and track cross clicks in your Process


## [0.3.27] - 2023-10-04
### Helm changes
- Applications versions:
    - server - 5.34.0
    - frontend - 5.34.1
    - realtime - 3.0.4
    - control-tasks - 2.14.0
    - widget - v1.8.0

### Improvements

#### 1. Added new functionality Filters in Events
   Filters are applied based on the event creation date and event owner.
   The filter can be applied to all events (All stream) and within a specific stream.
   The filter resets when the Events section is closed or when the page is refreshed.

#### 2. Improved Import/Export functionality. Now, all actor relationships with the hierarchy type are exported and imported along with the actors.

#### 3. Added a new attachment component. Suitable for simultaneous uploading of multiple files. https://control.events/script.html#tag/attachment

#### 4. Increased the maximum file size that can be uploaded to the cloud version to 100 MB. https://admin.control.events/

#### 5. For event types: updateReaction and deleteReaction received via the user API webhook, added the parameter payload.treeInfo.rootActorFormId to the data model.

#### 6. For public API methods:
   getAccountNames - https://control.events/api.html#operation/getAccountNames
   getCurrencies - https://control.events/api.html#operation/getCurrencies
   Changed the default value of the withStats parameter.
   The new default value for withStats is false.
   Note: If you pass withStats: false, the method will work much faster.

### Bug Fixes:
#### 1. Fixed the display of the API key avatar in the chat widget.

#### 2. Fixed bulk tag replacement in the settings for the Currency_Account pair.

#### 3. Fixed the formation of the sessionData object for SSO users, which is sent to the script process receiver. Now, the sessionData structure is consistent with what is sent for users with other types of authorization.


## [0.3.26] - 2023-09-27
### Helm changes
- Applications versions:
    - server - 5.33.0
    - frontend - 5.33.0
    - realtime - 3.0.4
    - control-tasks - 2.13.0
    - widget - v1.7.0

### Improvements

#### 1. New types of accounts have been introduced: String and Actor ID, and the Accounts page in the actor's panel has been redesigned.
#### 2. Improved the display of icons on user avatars through the API. They now appear in all places in the Simulator.
#### 3. Added a new section in the Simulator - Outer Graph.
   Outer Graph is a public graph where any company (workspace) owner can configure their company's card and publish it to the public graph for interaction with clients and partners.
#### 4. Implemented the opening of custom actor creation forms through the Actors bag.
   If a system form is selected when creating an actor in the Actors bag:
   Dashboards, TransfersFilter, AccountTriggers, ActorFilters, TransactionFilters
   Then a non-standard custom form will automatically open for these forms, as this form is specific to each of these types of actors.
#### 5. Dashboards improvements:
##### 5.1. In the dashboard constructor, the ability to sort accounts on the chart has been added.
##### 5.2. In the dashboard constructor, the ability to configure a legend that will be displayed on the chart has been added.
#### 6. In the mobile version, a "Make transfer" button has been added to the main screen for quick transfer creation from a smartphone or tablet.
#### 7. Import/export:
   Made it possible to import without deleted objects in the actor's data.
   If there are deleted objects in the actor's data:
   Objects: actors, currencies, actor names
   They are deleted from the structure during export, and the export is done without these fields. Accordingly, during import, these fields will not be present in the actor's model.
#### 8. Optimized the API for retrieving transactions and transfers. Response time has significantly decreased.

### Scripts:
#### 1. Added functionality for auto-submit for the Button component.
   https://control.events/script.html#tag/button
   extra.autoSubmit
#### 2. Introduced a new toggle component.
   https://control.events/script.html#tag/toggle
#### 3. Introduced a new slider component.
   https://control.events/script.html#tag/slider
#### 4. In the table component, added functionality for clickable rows in the table.
   https://control.events/script.html#tag/table
   body[].clickable

### Bug Fixes:
#### 1. Fixed a case where it was impossible to revoke access rights to an actor for a user.
#### 2. Fixed a bug where custom actor colors were not saved when creating a new actor.
#### 3. Fixed the display of the select component. Sometimes, an empty space was added at the end of the list.


## [0.3.25] - 2023-09-06
### Helm changes
- Add `apiGateway` parameter in `server` configmap
- Applications versions:
   - server - 5.30.0
   - frontend - 5.30.0
   - realtime - 3.0.3
   - control-tasks - 2.11.2
   - widget - v1.5.0

#### Improvements
#### 1. Implemented dashboard functionality.
Dashboards are graphical panels with data sources that include account balances or the number of transactions on them. Dashboards can be displayed as charts on graphs. Dashboard chart is an actor in the Dashboards system form.

How to add/create a chart:
##### 1.1. In the Actors bag, create an actor in the system form: Dashboards.
##### 1.2. Click the "Add chart" button on the layer.
##### 1.3. On the graph, use lasso to select actors, choose "Add chart," and a chart will be automatically created using the selected account_currency pair on this graph (top right). You can then edit and refine this dashboard.

 - Title: Dashboard name
 - Chart type: Bar, Line, Pie, Doughnut, Funnel, Table
 - Period by default: The dashboard will be generated by default for the selected period, which can be changed on the chart itself.
 - Account value type:
 - Count of transactions: The dashboard will display the count of transactions on the selected accounts.
 - Account amount: The dashboard will display balances on the selected account: debit, credit, or total.
 - Actor: Up to 20 accounts can be added for display on a single dashboard. You can also change the position of the account using drag-and-drop, affecting its placement on the dashboard.
 - Use actor's color: If checked, the dashboard will use actor colors; if not, random colors from the library will be used for dashboard construction.
 - Display the total: If checked, the dashboard will display the total, which is the automatically calculated sum of all added metrics. If not checked, the total will not be displayed.

#### 2. Added the ability to export transactions and transfers along with accounts.
   This is an optional feature configured in the Import & Export section -> Export -> Edit (on an already formed selection). Check the "Export accounts with transactions and transfers" option.
#### 3. Implemented an error page. In case the service is not working, the user will be directed to this page with the option to refresh it.
#### 4. Set the default graph and layer name based on the name of the first actor added to the layer.
#### 5. Improved the rename function throughout the system.
#### 6. Added a search function for extra parameters in the transaction list interface.
#### 7. Enabled customization of actor images added to the graph. To do this, go to the contextual menu of the actor-image on the graph -> Customize image. Available actions include changing opacity, bringing to the front or sending to the back, and resizing.
#### 8. Added an "Invite users" button in the left sidebar for quick user collaboration.
#### 9. Added an API icon for users. Now, near the API user's avatar in any part of the system, a mini API icon is displayed to quickly visually distinguish regular users from API users.
#### 10. Scripts: Added support for the "skipSubmitOnChange" parameter to all components that support "submitOnChange." To ignore the next "submitOnChange," set "skipSubmitOnChange": true in the changes for the relevant component. To stop ignoring, set "skipSubmitOnChange": false. After ignoring a submit, the component will work in standard mode.
#### 11. Implemented the ability to export the entire workspace. This can be done in the Import & Export section. Workspace export is available for roles Owner and Admin. It exports all entities in the workspace without additional access rights checks. The generated file will be no different from the one formed during partial export and can be imported into another workspace or environment.
#### 12. Improved export considering the case when deleted actors are present in the data of an actor. Now, in such cases, there will be no error, and the export will proceed based on the "as is" principle, and it will be imported the same way.
#### 13. Bugfix: Fixed a bug where file export failed due to permissions granted to a group.
#### 14. Bugfix: Fixed UI bugs in the actor card constructor and its display on the graph.


## [0.3.24] - 2023-08-19
### Helm changes
- Add `apiGateway` parameter in `server` configmap
- Applications versions:
    server - 5.27.2
    frontend - 5.27.0
    realtime - 3.0.3
    control-tasks - 2.8.0
    widget - v1.4.0

#### Improvements
[Release notes Simulator (5.25.0)](https://doc.corezoid.com/docs/simulator-5250) 02.08.2023
1. Implemented the Actor card view functionality. You can configure the actor card on the actor creation/edit form under the "Actors Card" tab. In the constructor, you can specify what information from the actor will be displayed on the card. Available options include:

Avatar
Preview of any selected layer
Account balances (up to 3)
Actor fields (up to 2)
Actor description
+ You can add a button that will trigger a selected online chat widget.
To open an actor's card on the graph, select "Show actor card" from the context menu. This way, for selected actors, their card can be displayed on the graph, providing more informative content than just avatar + title.
2. Implemented graph loading from cache. While synchronization of changes is ongoing, the graph is available in read-only mode. After synchronization is complete, the graph can be edited. This is done to speed up the loading of large graphs.
3. Started adding actor change history:
Event about sharing rights during actor creation.
The initial value of a field.
Scripts
1. Added the ability to embed a comments widget in scripts.
To do this:

In the script constructor, add the actorId of the comments widget to the widgets file:
```
{ "ctrlSettings": Unknown macro: \{ "webComments"}
}
```

To add the comments widget to a page, add a widget component of type webComments. [Script Widget Documentation](https://control.events/script.html#tag/widget)
2. Introduced a new OTP component - [OTP Component Documentation](https://control.events/script.html#tag/otp)


[Release notes Simulator (5.26.0)](https://doc.corezoid.com/docs/simulator-5260) 09.08.2023
1. Added a progress bar when adding images to a layer.

Bugfix
1. Fixed an issue with duplicating actors when moving them between layers.
2. Fixed the display of dropdown lists when they were hidden behind a form. They should now open above the form.


[Release notes Simulator (5.27.2)](https://doc.corezoid.com/docs/simulator-5270) 19.08.2023
1. Implemented an API endpoint for uploading base64-encoded images:
`/upload/base64/{accId}`
Input data example:

```
{ "file": "iVBORw0KGgoA...", "originalName": "fileName.png" }
```

2. Enabled the ability to edit currencies for all users who have the permission `ACCOUNTS_MANAGEMENT` in the single space.

Bugfix
1. Fixed a case where sharing did not work when cloning an actor if a participant was removed from the workspace.
2. Fixed errors that occurred when editing a transaction filter.
3. Fixed email sending when creating a new event in https://admin.control.events/.


## [0.3.23] - 2023-07-26
### Helm changes
- Switch to a public `redis` image
- Add new parameter to `opentelemetry` - `enabled: false|true` to off|on tracing (view values.yaml -> opentelemetry)
- Chage `initialDelaySeconds` for server `readinessProbe` and `livenessProbe`
- Applications versions:
    server - 5.24.0
    frontend - 5.24.0
    realtime - 3.0.1
    control-tasks - 2.5.1
    widget - v1.1.1

#### Improvements
1. Created a comments widget. Instructions for use: https://drive.google.com/file/d/1bAmjjej__DSSnCza1rqQ5L-_zWGlkFXR/view

2. Export/Import. In the form builder, as a data source for dropdown and multiselect fields, you can choose "Account names" and "Currencies." We improved the export functionality to recursively fetch accounts and currencies during the export process, and after importing, they are replaced with the corresponding newly created accounts and currencies in the actors.

3. Moved starred events from the sidebar menu to the system stream named "Starred."

4. Implemented recursive updating of account balances based on formulas. If there is a chain of dependent formulas, updating the balance at the bottom account will trigger updates for all dependent formula balances in the chain going upwards.

5. Implemented the functionality for transfers. This can be found in the "Transfers" section under the "Simulator" menu. A transfer allows moving funds from one actor's account to the account(s) of one or more other actors (with a limit of 20 recipients per split). For a transfer to be successful, all transactions generated by the transfer must be carried out atomically. If at least one transaction fails (e.g., due to a limit on the account), the transfer will not occur. Transfers are only possible between accounts with the same currency. In the "Transfers" section, you can create transfers, view the list of transfers, apply quick filters, or configure and pin more complex ones. It's also possible to view all details of a specific transfer.

6. Added the "transferId" field in the "transactions" section. If the field is not empty, it indicates that the transaction was generated by a transfer.

7. Renamed the "Bets" section to "Events" and correspondingly "bet" to "event."

8. Developed the backend for account balance-based dashboards. This functionality will be available in upcoming releases.

Scripts:
1. Added a response protocol to the sync API with code 205. In response to "/send," it is now possible to specify the command "redraw the page with the new viewModel" without refreshing the page completely. This implementation allows for restructuring and replacing the contentLoop of the page. https://control.events/script.html#tag/send-form
2. Fixed a bug that prevented real-time functionality from working after switching to the nextPage.


## [0.3.22] - 2023-07-12
### Helm changes
- Add `opentelemetry` for future monitoring
- Add `linkedInPartnerId` and `metaPixelId` optional parameters
- Applications versions:
    server - 5.22.0
    frontend - 5.22.1
    realtime - 3.0.0
    control-tasks - 2.4.0
    widget - v1.0.50

#### Improvements
1. Added functionality for group sharing of actors on the graph. Select multiple actors using Shift or lasso -> Share access and grant access rights.
2. Newly created actors are now immediately added to the Recent section in Actors bag.
3. Added support for formula calculations over a period of time.
4. Implemented backend for transfers (transactions between multiple actors). A new section called Transfers will be available in future versions
5. Created an API filter for parameters of nested actors.
6. Implemented an API for searching by "ref" in nested actors.
7. Started adding the newly created actor to the "Recent" section in the Actors bag.
8. The text field does not resize during event description editing.
9. By default, the workspace owner is granted "Edit" permissions for actors.
10. Fixed the bug that prevented entering numbers with a dot or comma in the "amount" field of the transaction creation form.

Scripts
1. Added screenshots and more descriptions to each component in the documentation.
2. Added a Style section to the documentation - https://control.events/script.html#tag/style - providing an example of how to change the color theme for your script. Also added CSS support to components that previously did not have it.
3. Added input mask support for the Edit component.
4. Added a script protocol parameter for controlling the opening of external links (in a new or current tab).
5. Enabled the execution of changes on submit for any forms on the page. (Previously, changes could only be made to the form on which the submit occurred). The changes object should include a formId parameter for executing such changes.
Example:
```
{
  "code": 200,
  "data": {
    "changes": [
      {
        "id": "componentId",
        "formId": "anotherFormId",
        "visibility": "hidden"
      }
    ]
  }
}
```
6. Added support for resettable (removing selected value) in the select component - https://control.events/script.html#tag/select.
7. Integrated with Onfido (Digital ID Verification) at the widget component level.
https://control.events/script.html#tag/widget -> type: onfido
8. Enabled applying changes to the extra attribute in the widget component.
9. Added the "copy" component. The copy chip allows copying information to the clipboard. It can also be used within the table component. https://control.events/script.html#tag/copy
10. Added tooltips to all folders and objects within folders in the script constructor.
11. Added more examples in the style of: https://control.events/script.html#tag/style


## [0.3.20] - 2023-06-21
### Helm changes
- Removed subchart for `Cron` and cron's parameters
- Renamed `postgres-secret` and `postres-secret-root`
- Add `annotations` in Secret for postgres
- Add new parameter in values file for postgres annotation `.Values.global.control.secret.postgres.annotations`
- Add `https://*.onfido.com` in `Content-Security-Policy`
- Applications versions:
    server - 5.19.0
    frontend - 5.19.0
    realtime - 2.0.0
    control-tasks - 2.2.0
    widget - v1.0.47

#### Improvements
1. Implemented Triggers functionality.
Triggers are used to receive signals (via webhook API Key) about reaching target balances or transaction counts on accounts.
A Trigger is an actor created in the system as AccountTriggers.
A Trigger can be applied to an account balance or transaction count, as well as total, debit, or credit.
A Trigger can have an end date, which is the date after which the trigger conditions will no longer be checked.
A Trigger can be checked periodically.
Triggers are divided into three zones: lower, normal, and upper. The zone settings are controlled by the parameters: Lower target value and Upper target value.
Once a change in the zone occurs, corresponding to a change in the account balance or transaction count, a webhook with type "trigger" is sent with signal details.
Triggers are added only to the accountName_currency pair. Therefore, any actor associated with that pair will have the trigger applied.
To use a Trigger, access needs to be granted to the API key for the accountName_currency pair and the Trigger actor.
In the interface, the trigger history can be viewed. To access the history, click on the Trigger history icon next to the accountName_currency parameter added to the actor. Alternatively, select the Trigger history section in the Trigger actor's menu.
In the history, the delivery status of the webhook can be viewed, along with the details that were sent, and the signal can be resent.

2. Increased the limit for sending atomic transactions to 20 per request. https://control.events/api.html#operation/createTransactionAtomic

3. Optimized/improved the search for actors and forms in the interface.

4. Implemented a balance display format - seconds. It can be configured in the accountName_currency pair creation/edit interface.
The account balance is converted to seconds.
For example:
Balance: 100 - Displayed as 1 min 40 sec
Balance: 3600 - Displayed as 1 hour
Balance: 86,401 - Displayed as 1 day 1 sec

5. Updated the component for working with emojis in the interface and fixed bugs related to emoji usage.

6. Added a method description for creating an accountName_currency pair to the documentation. https://control.events/api.html#operation/postAccounts

Scripts:
1. Modified the settings for authorization of anonymous users to allow embedding the anonymous script (Anyone with the link) as an iFrame on any websites.

2. Implemented the ability to customize the preloader on scripts using CSS:
.progressBar

{ color: red !important; }

Widget:
1. Added the ability to pass the real IP address of the user accessing via the widget in the meta info.

2. Implemented a callback system for the widget events:

When the messenger is opened, you can hook into the event using the following function argument:
```
ctrl('webWidget', 'onOpen', function() { // Do stuff }
);
```

When the messenger is closed, you can hook into the event using the following function argument:
```
ctrl('webWidget', 'onClose', function() { // Do stuff }
);
```


## [0.3.19] - 2023-06-08
### Helm changes
- Applications versions:
    server - 5.17.0
    frontend - 5.17.2
    realtime - 2.0.0
    control-tasks - 2.1.0
    widget - v1.0.45

- `Cron` application is deprecated in current helm version. Before `helm upgrade ...` in values file set `.Values.global.control.cron.app_enabled` to `false`.
- Reatime: Add port for metrics. Can set `.Values.global.control.realtimeMetricsPort` or will be use default port `9100`
- Ingress: Add
```
more_set_headers X-Real-IP $remote_addr;
more_set_headers X-Forwarded-For $http_x_forwarded_for;
```
for forward real user IP in widget.

#### Improvements
1. We have implemented the functionality for group actions on Accounts.

In the Accounts section, you can select multiple accounts and grant access rights to all pairs associated with these accounts in bulk. Please note that access will only be granted to those pairs for which you have the Edit permission.
If you navigate inside a specific Account, you can select multiple pairs and mass assign access rights to them or manage tags for these pairs in bulk.
2. We have introduced access rules mapping during the import of .graph files.
This feature allows you to inherit the access rights that were present in the exported file onto users and groups within the workspace where the import is being performed.
Mapping can be performed in a one-to-many manner.

3. In all sections where group actions are available, we have implemented the Multiple choice feature using the Shift key.

4. We have developed a real-time expiration script for scripts running in events.

5. We have added the functionality to drag and drop images onto the graph.

6. We have replaced the control-crons service with control-tasks. This service is responsible for executing asynchronous tasks. It is more optimized than its predecessor.

7. Added a comment stream on the graph:

Layer's reactions: reactions related to the layer itself.
Comment area: a stream of events with their comments created on this layer using the lasso tool.
To open the stream, click on the "Stream" button on the bottom panel while on any layer.
7.1. When creating an event using the lasso tool, a modal window now opens with a standard event creation form. This allows us to manage access rights to different events on the same layer.

8. Added the ability to quickly switch between periods in transaction filters in the Transactions section. Switching is done using the < or > arrows. For example, if a 30-day period is selected and the arrow is pressed, the period will change forward or backward by 30 days in a single click, and the corresponding data list will be loaded.

9. Added an API method to retrieve accounts for a list of actors.

10. Implemented the backend for triggers on accounts. The functionality will be available in the next release on production.

11. Fixed a bug.

Scripts:
1. In the notifications component, we have enabled line breaks in notifications.

2. Added tooltip support as a property for components like labels and buttons. https://control.events/script.html#tag/label

3. Implemented real-time functionality in Scripts:
How it works: The server (Corezoid) can call the public API to send a real-time package of changes to a specific user on a specific script page.
Any changes supported by the script protocol can be passed in real-time, including changes, notifications, and ctrl.
Example request:
POST
{baseUrl}/pages/realtime/{scriptActorId}/{env}/{page}

baseUrl: The host of the public API (e.g., https://api.control.events/v/1.0)
scriptActorId: The actorId of the script
env: production or develop
page: The identifier of the page (e.g., index)

Body:

```json
{
    "data": {
        "changes": [
            {
                "id": "component-id",
                "formId": "info"
            }
        ],
        "notifications": [
            {
                "title": "t1",
                "type": "success"
            }
        ],
        "ctrl": [
            ["q", "w"]
        ]
    },
    "receivers": [
        {
            "userId": 1
        }
    ]
}
```

 - changes: Follows the protocol specified at documentation https://control.events/script.html#operation/sendForm. The difference is that the formId parameter is required in each object. This allows making changes to any form on the same page using real-time.
 - notifications: Follows the protocol specified at
 - ctrl: Follows the protocol specified
 - receivers[].userId: Retrieved from requests: `sessionData.userInfo.id`. Multiple active script users can be targeted with a single request.

The response to the request will always be 'ok', even if the client did not receive the package of changes. For example, if the browser tab is closed or the user is already on another page.

*The user's API must have access to scriptActorId to execute these requests.*

Widget:
1. Removed the display of reactions (Signed, Done, Rate) in the widget. The corresponding text messages are now displayed instead of labels.
2. Removed the automatic zoom-in of the chat widget when opened on iOS.

## [0.3.18] - 2023-05-31
### Helm changes
- New applications versions:
    server/cron - 5.15.2
    frontend - 5.15.1
    realtime - 2.0.0
    widget - v1.0.43

#### Improvements
1. Implemented actor copying functionality.
1.1. The Actors bag provides 2 options:
Make copy: creates a single copy of an actor.
Multiple copy: specifies the number of copies, from 1 to 50, and launches an asynchronous process to create the required number of copies.
1.2. Scripts: Only the Make copy option is available, which also copies the script content (pages, config, locale) and Corezoid process connection parameters.
1.3. Communications: Only the Make copy option is available, working similarly to the Actors bag.
When creating a copy of an actor, its ref, links, access rights, and attachments are not copied.
However, the access rights from the form will be inherited, as in the normal actor creation conditions.
2. By default, when granting access rights to workspace objects to the workspace owner, all access rights are given.
3. Added functionality to create a new workspace from the Simulator interface, without switching to Single space.
4. Updated the Manage access rules form. The Done button is inactive until Add is pressed.
5. Bug fix implemented.

Widget
1. Implemented functionality to confirm that the conversation will not be anonymous:
If a user accesses the chat widget installed on any website and already has an active session in that browser at https://admin.control.events/, they will see a window where they can choose to:

Start an anonymous conversation
Start a conversation under the current account
This determines how the user profile will be displayed in the operator's admin panel (anonymously or not).
2. Styled the system button "New Conversation" to match the widget's color.
3. Added support for SSO authentication in the widget. Instructions for usage will be available in the upcoming documentation releases.
4. Fixed a bug with chat activation on certain screen resolutions of mobile devices.
Scripts
1. Added hotkeys for undo/redo in the script editor.
2. Implemented backend support for real-time script execution. The functionality will be available in upcoming versions.
3. Bug fix implemented.


## [0.3.17] - 2023-05-25
### Helm changes
- New applications versions:
    server/cron - 5.14.0
    frontend - 5.14.1
    control-tasks - 1.0.13
    realtime - 1.1.6

- Add new parameter `.Values.global.control.cron.app_enabled` for future switch from `cron` to `tasks` (need add to values file with `true` value, e.g. `app_enabled: true`).
- Add new parameter `Values.global.control.server.allow_autotests` for future autotest (no change in `values.yaml` need)

#### Improvements
 1. In the Actors bag settings form, a new field called "owner" has been added to the filters. This allows filtering actors based on their owner.
 In the public API "actors_filter," a new field called "ownerId" has been added.
 2. Transactions now include additional fields: "account_hold_amount" and "available_amount," providing more details about the transaction.
 3. The default size of the actor's sidebar panel has been increased. There is no longer a horizontal scroll on the tabs.
 4. Various bug fixes and optimizations have been implemented, resulting in improvements and enhancements.


## [0.3.16] - 2023-04-03
### Helm changes
- New applications versions:
    server/cron - 5.12.0
    frontend - 5.12.1
    control-tasks - 1.0.11
    widget - v1.0.42


## [0.3.15] - 2023-04-03
### Helm changes
- New applications versions:
    server/cron - 5.12.0
    frontend - 5.12.1
    control-tasks - 1.0.11
    widget - v1.0.42

- Add new block in `control-tasks` to work with `http` protocol (use `https://` by default):
```
"protocol": "{{ .Values.control.protocol | default "https://" }}"
```
- Add new block in `control-tasks` to work with insecure ssl certificate (use `false` by default):
```
"insecure_skip_verify": "{{ .Values.control.insecure_skip_verify | default "false" }}"
```
- Add files `monitoring.yaml` for tasks, frontend, realtime, server templates and defines for future monitoring.

#### Improvements
1. User profile functionality has been implemented to establish communication between any actor in the workspace and the user. In the left sidebar, a Profile section has been added, which is a system layer of an actor associated with the user. By default, it is a default actor without custom parameters.
To change the association of the user with an actor, you need to enter the edit mode of any actor, toggle the Optional fields switch, and fill in the Single account user field. This field displays all the users in the workspace.
The following conditions must be met to perform the association change operation:
- The user making the changes must have the "The right to modify system actors" permission in the Single space.
- The user must have the rights to modify the actor they want to associate with the user.
At any given time, one user can only be associated with one actor.
In places where users are displayed (such as the list of users shared on an object or the object owner), it is now possible to click on a user. If the actor associated with the user is accessible, it will open that actor. If there are no permissions, a short card with system information will be displayed.
1.1. A display mode for any actor has been added to the "Profile" graph. Profile allows for displaying an actor's card directly on the graph without opening the sidebar.
To open an actor as a Profile, you need to right-click on the actor on the graph and select the "Expand profile" option.
2. REF has been added for forms. REF is necessary for future form merging, and it is more convenient to work with than using ID when versioning processes.
3. The ability to search for actors in the Actors bag by actor REF has been implemented. Simply enter the actor REF in the search bar.
4. While configuring sharing for a group, the participant count has become clickable. Clicking on it displays a list of all participants.
5. In the Forms section, a search by form ID has been added.
6. An API method has been implemented for deleting files. https://control.events/api.html#operation/removeAttachment
If a file is attached to an actor, it cannot be deleted directly. First, the actor must be deleted.
7. The filter query parameter has been added to the following methods: https://control.events/api.html#operation/getLinked and https://control.events/api.html#operation/getLinkedActors
8. Formula-related issues have been fixed:
- The balance of an account with a formula now updates on the graph.
- The balance of an account with a formula updates without the need to re-save the formula.
9. Fixed a bugs.

#### Widget:
1. The size of user avatars in the widget has been increased.
2. The size of the text input field in the widget has been increased to accommodate up to 5 lines.

#### Widget:
1. The select component, type: autocomplete, has been improved. A 0.5-second delay has been added after text input completion before sending a "send" request to Corezoid.


## [0.3.14] - 2023-04-19

### Helm changes
- New applications versions:
    server/cron - 5.10.2
    frontend - 5.10.0
    control-tasks - 1.0.11

- Removed from server and cron configmaps next parameters:

```
browserExtensionsSecret
googleApiKey
locales
session:
  ttl:
  cookieName:
connectors:
  syncApiUrl:
corezoid:
    apiSecret:
    companyId:
    processes:
        sendEmail:
            convId:
        accRegistrations
            convId:

channels:
  gmail:
    clientId:
    clientSecret:
    ignoredDomains:
```

#### Improvements
1. Created user Groups.
1.1. Purpose of groups: for more convenient and fast management of access rights to system objects.
1.2. How to work with groups:
1.1.1. Groups can be created and users added to them in Single Space -> Groups.
1.1.2. When sharing access rights to any objects in the system, it is now possible to choose individual users or groups.
1.1.3. Access rights are merged if a user is in multiple groups or added separately.
1.1.4. API Keys can be added to groups.
1.1.5. If a user is added to a group, all objects in the system shared with that group will immediately become available to them.
2. Added the ability to configure a filter in the Actors bag interface based on the updatedAt field.
3. Added the ability to filter actors only by nested forms (based on the presence of some nested form in the actor).
4. Implemented real-time event addition to the stream based on the "creation of a link between actor-event and actor-stream" trigger.
5. We have resolved bugs

#### Widget:
1. Removed scrolling from the preloader script that runs in the widget.


## [0.3.13] - 2023-04-12

### Helm changes
- New applications versions:
    server/cron - 5.9.0
    frontend - 5.9.0
    widget - v1.0.38

#### Improvements
1. Added the ability to use ">" and "<" in actor filters for custom fields with calendar type.
2. Increased the size of the All forms window in Actors bag. Added a preloader when searching for forms.
3. Added a tooltip when hovering over the workspace name in the workspace list.
4. Fixed the display of the actor count in the filter.
5. We have resolved bugs.

#### Scripts
1. Added examples of dateFormat to the documentation: https://control.events/script.html#tag/edit


## [0.3.12] - 2023-04-06

### Helm changes

- Remove service for `control-tasks`


## [0.3.11] - 2023-04-06

### Helm changes

- New applications versions:
    server/cron - 5.8.4
    frontend - 5.8.0
    widget - v1.0.38
- Add `wss://global.vss.twilio.com` to `Content-Security-Policy`
- Fix `service` for `control-tasks` - set correct `targetPort`
- Add possibility to set redis database - `.Values.global.control.redisDb` - set from 0 to 15 (default: 0 )

#### Improvements
1. Added a new section called "Transactions". This is a separate interface for working with transactions:
On the main screen, there is the ability to apply quick filters by period, account name and currency pair, account type and actors. There is also the ability to search for transactions by reference, comment or transaction ID.
By clicking on "+", a custom filter can be created and pinned to tabs (similar to Actros bag).
For any transaction from the list, you can click on it and go to its separate page to view details and share a direct link with someone.
Updated the "Make transactions" form.
2. Removed the "AllTime" option from the API request for getting the list of transactions. If no "from" and "to" parameters are passed in the request, the result will be for the last month of activity on the account.
3. Optimized the API request for searching actors by title and description.
4. Resolved the bugs.

#### Scripts:
1. Integrated with Twilio for embedding video calls in scripts.
Component widget, type: twilio. https://control.events/script.html#tag/widget



## [0.3.9] - 2023-03-29

### Helm changes

- Update `imagePullSecret` - add if require
- New application release

### Application changes
#### Improvements:

1. Refined actor creation on the graph via the "+" button. Now, new actors appear next to the creation form instead of appearing in the center.
2. Added the ability to delete an actor from the account tree without fully removing it from the system.
3. Implemented back-end functionality for user groups.
4. Resolved a bugs.

#### Scripts / Widget:
1. Added a skeleton loader to facilitate script loading in the widget.
Additionally, a regular preloader was added to facilitate script loading in other areas such as events, graphs, and separate pages.


## [0.3.8] - 2023-03-16

### Helm changes

- New application release
- Update Chart.yaml files for applications


## [0.3.7] - 2023-03-01

### Helm changes

- New application release


## [0.3.6] - 2023-02-22

### Helm changes

- New application release


## [0.3.2] - 2023-02-09

### Helm changes

- New application release
- N.B.! For this version you need Single-Account application with Singlespace backend.


## [0.2.6] - 2023-01-19

### Helm changes

- New application release


## [0.2.3] - 2022-12-20

### Helm changes

- Enable `API` variable for `cron` application.


## [0.2.2] - 2022-12-20

### Helm changes

- Update variable `session` for server, cron and realtime.
- Add `liveness` and `readiness` for cron.
- Add `checksum/config` for `cron` deployment.
- Code optimization.


## [0.2.1] - 2022-12-19

### Helm changes

- Add variable `session.cookieName` for cookie for auth.


## [0.2.0] - 2022-12-19

### Helm changes

- Remove `ElasticSearch`. From this version backend don't use `ElasticSearch`.
