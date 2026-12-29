# Grocery decision dashboard

This is a presentation-only redesign of the actual grocery reached with E. No
new food identity, purchases, wallet write, nutrition rule, save field or progress
coefficient is introduced. Existing catalogue prices, artwork and buy callbacks
remain authoritative.

- Fixed status strip separates current reserve, readiness/mode and active boost.
- Product cards compare nominal energy per ruble and what would actually enter the
  current capped reserve if consumed now. Free portion remains one per career.
- A scrollable guide shows the existing authentic product images/descriptions,
  price, energy value and game-only boost rules. Guide navigation doesn't spend or
  consume. Product information remains visible without opening it.
- New balance/quality modes are shown **only** when live nutrition_status exposes
  the mechanics-owned `fat_mode`, `growth_rate`, and `quality_kcal` fields. Legacy
  source has no cut/bulk claims; no save fields are introduced by this view.
- UI is tested at 800×600/130%, 960×540/130%, and headless 1920×1080/130%. The
  actual native proof workflow compares both versions on Windows forward_plus/D3D12,
  with exact source and original framebuffer hashes. The actual E, mouse, purchase,
  persisted stock, backpack consume, protein buy/use and reopen routes must agree.

The independently developed composition-system changes require integrated native
verification before claiming new mechanics are live. No real-world dietary or
pharmacological guidance is implied by these in-game values.

## V2 visual acceptance fixes

The first native gallery revision was rejected on usability even though its 5/5
technical matrix passed. At 800×600/130% it hid the very paid food actions this
feature was meant to help choose; at 960×540 receipt expansion clipped the meal
buy action. V2 prioritizes paired paid foods first, uses a 2×2 compact catalogue
with horizontal action lanes at both sizes, keeps the actual receipt in the same
footer row, and adds deliberate scroll fallback for constrained layouts. The
full nominal and current effective calorie values remain in the guide; a capped
refill is shown directly in the product card. The guide opens at paid product
comparison, with explicit keyboard/mouse navigation to rules and back. Native
assertions now check the actual purchase button and complete card rectangles,
receipt bounds, guide jumps, readable text and selected/purchased card exposure.
