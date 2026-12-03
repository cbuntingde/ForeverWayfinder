# Third-party data notices

## OpenMap place data

`Travel.lua` adapts the dungeon/raid entrance table (`MapPlaces.instances`) and
the boat, zeppelin and airship dock table (`MapPlaces.transports`) from OpenMap's
generated Forever data:

- Source: <https://github.com/openmap-world/openmap>
- File: [OpenMap/Data/Forever/Places.lua](https://github.com/openmap-world/openmap/blob/fa2df50540b31a25c8b4e5ae632e3edc444b2932/OpenMap/Data/Forever/Places.lua) (base tables from build 1.60.1.70245, with some instance metadata from 1.60.1.70888)
- Retrieved: 2026-11-29
- Changes: reduced to the fields this addon uses, the "Zepplins" typo fixed in
  one route label, and world-yard positions converted at runtime.

OpenMap is distributed under the MIT License:

```
MIT License

Copyright (c) 2026 OpenMap contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
