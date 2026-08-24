# Changelog

Format: [keep a changelog](https://keepachangelog.com/en/1.1.0/).
Version headings match `manifest.json`'s `version`.

## 1.1.0

### Added

- An OMEGA RANDOM EDITION title screen: the logo ships as an asset override,
  and the ribbon under it is a strip `tools/make_ribbon.py` renders from the
  engine's bundled Plain Pixel face.

### Changed

- Oak's Lab balls now announce what they actually hold. The Pokedex entry,
  the "So! You want the..." ask and the "received a..." line all name the
  rolled species; the gift itself still goes through `pokemon.before_give`,
  so the swap happens in exactly one place.
- Viridian Mart and the Viridian Pokemon Center are excluded from warp
  pairing. Oak's Parcel is only handed over inside that mart and it gates
  the Pokedex, so a re-paired door stranded the opening quest. 683 door
  endpoints are randomized now, down from 689.

## 1.0.0

### Added

- One seed per playthrough, derived from the player's name and the local
  start time, minted once and stored in the save's `modData`.
- Wild encounter species randomization with the slot's level held.
- Ground item ball shuffling, with key items pinned in place.
- Mart restocking from the vanilla shop catalogue.
- Randomized movesets for rolled wild encounters.
- Randomized Oak's Lab starters, all three distinct.
- Two-way warp pairing for every door outside Pallet Town and the
  excluded set.
- Randomized map music outside Pallet Town.
- A `BCR SEED` row on the OPTIONS menu.
