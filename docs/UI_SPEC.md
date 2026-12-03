# Island interface

The handwritten drawings place playback beside an adjacent calendar and to-do list. On the built-in display, Home opens to 920 by 258 points and extends 78 points to the right of center while the camera cutout stays aligned. The left side shows playback controls and artwork. The right side lets the user pick a date and complete tasks, with a month grid at regular width and a week strip on smaller split layouts. The lower strip gives direct access to Focus, Shelf, Clips, Workspaces, Controls, and volume. Narrow layouts use a module button on the right. The left side of the top strip stays clear.

## Shape and hierarchy

The island is a black extension of the bezel. The top edge meets the display edge and the lower corners round into the content. AppKit supplies the notch and visible screen geometry. Reuse the shape and hit bounds for idle wings, expanded content, transient banners and file drop.

| State | Visible content |
| --- | --- |
| Idle | The notch silhouette, with no filler content |
| Compact activity | One immediately actionable activity with a succinct label or meter. Playback shows artwork and track title, with the current lyric on the opposite wing when synchronized lyrics are available. |
| Expanded | Media and today's Study information share the Home surface. Keep focus, files, clipboard, workspaces and controls reachable from Home navigation. |
| Transient event | One concise, prioritized notification or HUD with any relevant actions |
| Interactive panel | The selected module with content scrolling inside the panel |
| Clipboard overlay | After the third distinct copy, recent cards hang in their own row outside the notch. They support direct copy and drag-out. The history panel remains available from the Clips shortcut. |

Use SF Symbols, readable text, restrained dividers, and monospaced digits for countdowns. Use real artwork where available. Scope motion to state transitions and honor the operating system's Reduce Motion setting. A decorative player animation communicates playback state.

## Interaction

Hover expansion follows the user's preference. Click the compact surface or use the menu-bar action to open it. Mouse-down on an interior control holds the notch open before any size change. An outside click or Escape returns to the compact activity. Transparent margins pass through pointer events. Keep application windows and protected/fullscreen workflows usable.

The shelf opens after the notch accepts a dropped file reference or when selected explicitly. Clipboard cards show only enough content to identify the entry. Pin and remove actions have accessible names. Show disconnected or permission-dependent controls with concrete setup information.

Compact notification and volume feedback should avoid stealing keyboard focus. Coalesce repeated adjustments. A transient state hands the surface back to the previous activity or selected panel when it expires.
