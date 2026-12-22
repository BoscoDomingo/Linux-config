# 2026-12-22 Install AI tools from their source repositories

Decision: Treat `BoscoDomingo/utils` as an upstream source. Home Manager acquires an editable checkout, then links skills and selected agents independently. Do not install the Jujutsu approval guard.

## Context

Keeping personal agents and hooks here mixed tool development with machine setup. The existing skills checkout already supports local edits and work-device paths.

## Options considered

1. Keep personal tools next to their installation code.
2. Consume them from source, as we would for third-party tools.

## Rationale for decision

Source links make edits available without copying definitions or publishing releases. Machine preferences, including which agent is the default, stay here. The guard interrupted routine work too often, so it remains available upstream only by explicit installation.
