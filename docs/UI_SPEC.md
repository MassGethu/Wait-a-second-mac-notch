# Island interface

The brief describes the opening view, music state and hanging clipboard. The supplied attachment contains the written descriptions. Sketch images were unavailable for comparison at baseline.

## Shape and hierarchy

The island is a black extension of the bezel. The top edge meets the display edge and the lower corners round into the content. AppKit supplies the notch and visible screen geometry. Reuse the shape and hit bounds for idle wings, expanded content, transient banners and file drop.

| State | Visible content |
| --- | --- |
| Idle | The notch silhouette, with no filler content |
| Compact activity | One immediately actionable activity with a succinct label or meter |
| Expanded | Existing Home navigation with media as a focal surface and quick access to Study, focus, files, clips and controls |
| Transient event | One concise, prioritized notification or HUD with any relevant actions |
| Interactive panel | The selected module with content scrolling inside the panel |
| Clipboard overlay | A short row of preview cards visually suspended from the bezel, with access to history |

Use SF Symbols, readable text, restrained dividers, and monospaced digits for countdowns. Use real artwork where available. Scope motion to state transitions and honor the operating system's Reduce Motion setting. A decorative player animation communicates playback state.

## Interaction

Hover expansion follows the user's preference. Click the compact surface or use the menu-bar action to open it. Keyboard and pointer actions should converge on the same presentation state. An outside click or Escape returns to the compact activity. Interactive panels retain focus until deliberately dismissed. Transparent margins pass through pointer events. Keep application windows and protected/fullscreen workflows usable.

The shelf reacts to a file drag and accepts copies of references to the selected originals. Clipboard cards show only enough content to identify the entry. Pin and remove actions have accessible names. Show disconnected or permission-dependent controls with concrete setup information.

Compact notification and volume feedback should avoid stealing keyboard focus. Coalesce repeated adjustments. A transient state hands the surface back to the previous activity or selected panel when it expires.
