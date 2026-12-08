# District events
One authority-owned event at a time; first opportunity after 25 seconds, then 50–85 seconds between finished events. If nobody is available the scheduler retries. Existing 30 NPCs only; strong athlete means a showcase by a strong resident, not spawning another character.
- Street cup: four residents enter a physical boxing bracket, two semifinals and a final, with actual arena results. The authority schedules travel and respects existing arena capacity and official player cup priority. District contest: two residents compete in real bodyweight push-up sets. Strong athlete: a strong resident walks to the yard and demonstrates a real set.
- Rivalry: two opposing faction members travel to the existing arena; the existing two-ring limit, spectator behavior and fight outcomes apply.
- Shared practice and record invitations: talk to the named resident with G, then choose the corresponding existing challenge. No forced player involvement.
- Both clients see the same event banner through the NPC checkpoint; actual scores are captured once, no invented progression. Existing local saves migrate lazily. Updated host validates the optional event field; old hosts carry it as unknown checkpoint data, subject to existing protocol compatibility.
- Regression checks included in tools/npc_test.gd. Native PC visual layout and event cadence need playtesting.
