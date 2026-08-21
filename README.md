# ACGI Mega Slice

Split models too big for the build plate into printable pieces, and price the
print. Made for quoting paid 3D printing work, where the question is not
"will this slice" but "what do I charge for it".

Two parts, sold separately:

| | |
|---|---|
| **ACGI Mega Slice** | The desktop application. Splits, estimates and quotes. Paid. |
| **ACGI Mega Slice for SketchUp** | A free extension that sends the current selection straight to it. |

Both are on the [Releases](../../releases) page.

## What the application does

Load a model of any size. It cuts the model into pieces that fit your build
plate, keeping every piece a closed solid, then works out what the job costs:

- **Material** by weight, priced per kilogram, for FDM and resin
- **Print time** from real printer profiles rather than generic defaults,
  including the hot end's melt rate and the minimum time a layer needs to cool
- **Machine time** and **electricity**, with per-country energy prices
- A **PDF quote** you can send to the customer

It also repairs meshes that will not slice: capping holes, closing open
surfaces, and rebuilding from voxels when a scan is past capping.

## The SketchUp extension

Free, and does nothing on its own - it is a bridge to the application.

Install `ACGI-Mega-Slice-SketchUp-<version>.rbz` through **Extensions,
Extension Manager, Install Extension**. You then get **Quote selection** and
**Quote whole model** on the Extensions menu, a toolbar, and **Quote in Mega
Slice** when you right-click a selection.

It writes the STL itself rather than going through SketchUp's bundled
exporter, so it can export only what is selected and control the
inch-to-millimetre conversion. Nested groups and components are flattened to
world space with their transformations, and mirrored components have their
winding corrected - without that a mirrored piece arrives inside out and reads
as a void rather than a solid.

Nothing in your model is changed. The extension only ever reads.

## Licensing

The application needs a licence, tied to one machine. Open **Licence** in the
application, send the identifier it shows, and a key comes back.

That identifier is a one-way hash. It says nothing readable about your
hardware and identifies nothing else about you.

The extension is free and needs no licence at all.

## Requirements

- Windows 10 or later, or macOS 11 or later
- SketchUp 2017 or later for the extension

## About the installer warning

The installer is not code-signed yet, so Windows SmartScreen warns on first
run: **More info**, then **Run anyway**. That is ordinary for a small
publisher and settles down as more people install it.

## Support

- Questions and bug reports: [open an issue](../../issues)
- Email: arch.andreev@acgi.site

---

(c) ACGI LTD
