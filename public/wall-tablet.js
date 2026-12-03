// @ts-check
// wall-tablet.js — the Random albums wall on a tablet: five columns, three rows, the covers sized so the three rows
// fill the screen (owner, 3 Dec, bug-list item 133), as the phone's wall is fitted (app.js measurePhoneWall). A tablet
// is a touch screen that isn't a phone (app.js decides the phone first); a desktop with a mouse keeps its 9 × 5.
// app.js asks it from applyWallGridSizing, computeAlbumCount and the resize watch; Mallard's core WallPrefs
// randomCols / randomCount hold the same 5 × 3.
(function () {
  "use strict";
  const COLS = 5, ROWS = 3;
  const COL_GAP = 14, ROW_GAP = 16;   // .album-grid.tablet-fit's gaps
  const TEXT = 56;                    // under a tile: its margin, two lines of title and the artist line
  const MIN_ART = 96;

  /** Whether this screen's wall is a tablet's: a touch screen first (app.js has already ruled a phone out). */
  function is() {
    return typeof window.matchMedia === "function" && window.matchMedia("(pointer: coarse)").matches;
  }

  /**
   * The largest square cover that lets three rows fit between the grid's top and the foot of <main>'s room (above the
   * player and the bottom row), never wider than a fifth of the width nor smaller than MIN_ART (a very short window
   * scrolls a little rather than shrink the covers to nothing).
   */
  function art(/** @type {HTMLElement} */ grid) {
    const main = document.querySelector("main");
    let w = window.innerWidth - 28, h = window.innerHeight - 204;
    if (main && main.clientHeight > 0) {
      const cs = window.getComputedStyle(main), box = main.getBoundingClientRect();
      w = main.clientWidth - (parseFloat(cs.paddingLeft) || 0) - (parseFloat(cs.paddingRight) || 0);
      const foot = box.bottom - (parseFloat(cs.paddingBottom) || 0);
      const top = grid.getBoundingClientRect().top + main.scrollTop;   // the grid's own top, below any heading
      h = foot - (top > box.top ? top : box.top + (parseFloat(cs.paddingTop) || 0));
    }
    const byWidth = (w - (COLS - 1) * COL_GAP) / COLS;
    const byHeight = (h - (ROWS - 1) * ROW_GAP - ROWS * TEXT) / ROWS;
    return Math.max(1, Math.floor(Math.min(byWidth, Math.max(MIN_ART, byHeight))));
  }

  /** Fit [grid] as a tablet's wall (or take the fit off where this isn't one). */
  function fit(/** @type {HTMLElement} */ grid) {
    if (!is()) { grid.classList.remove("tablet-fit"); return; }
    grid.style.setProperty("--tablet-art", art(grid) + "px");
    grid.classList.add("tablet-fit");
  }

  /** @type {any} */ (window).__tabletWall = { is, fit, count: COLS * ROWS };
})();
