# Favor variability system

This gameplay module is a self-contained copy of the Statistics Test tool's
Welch two-sample t-test and fixed-size rolling-sample logic. It does not load
the prototype scene or depend on its UI.

`default_configuration.tres` selects `default_profile.tres`. That profile
contains the five reference samples copied from `statistics_test/saved_tables.json`,
the 30-value sample window, and editable Favor threshold rules. A character can
be assigned a separate profile in the configuration's `character_profiles`
array by adding its stable actor ID to `owner_actor_ids`. A directed
owner/subject pair can instead use a profile from `pair_overrides`.

On the first Favor-changing interaction for a directed relationship, the
active reference is copied into that relationship's rolling sample. Each later
Favor change adds its actual Favor delta and evicts the oldest sample. The
resulting t statistic is added to the existing Favor change (`favor_per_t` is
editable); the existing Relationships service remains the source of truth.
Threshold rules switch the active reference table without resetting Favor,
matching the analyzer's behavior. A rule can optionally anchor Favor to the
target table's configured anchor, but this is off in the defaults.
Optional p-value/t gates can constrain Favor adjustments, table switches, or
data-only behavior tags. Behavior tags are exposed through
`FavorVariabilitySystem.get_active_behavior_tags(owner_id, subject_id)` and do
not currently alter NPC behavior by themselves.

Edit the `.tres` profile resources to change samples, gates, anchors, or
adjustment tuning. The persisted rolling windows and active gates are saved
under `favor_variability`; old save files start with empty analyzer state and
continue using the existing Favor values.
