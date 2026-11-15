# ADR-0001 — Recreate the stock face in Connect IQ

- **Date:** 2026-11-14
- **Status:** accepted

## Context

Ivan wants one change to the stock Instinct 2X face: the heart rate as a number next to the graph.
Stock faces are firmware; they cannot be edited or extended, and Garmin does not publish their
fonts, icons or layout.

## Decision

Build a Connect IQ watch face that reproduces the stock face and add the number to it. The stock
face is the specification: its geometry is traced from photos of the real screen.

## Consequences

- The face is only as close to stock as the platform allows. System fonts cover steps, seconds, sun
  time and date exactly; the large digits, the temperature and the icons are our own assets made to
  match (ADR-0002).
- Data comes from the public API, so it can differ from stock: weather and sun times need the phone
  to have synced, and the live heart rate is not always available to a watch face.
- Seconds can only be redrawn in low power through partial updates, inside a small power budget.
- Every firmware change to the stock face is invisible to us; the reference is the traced bitmap in
  `docs/reference/`.
