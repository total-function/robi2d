# Source schemas

These JSON Schema files describe the text source formats of the asset pipeline.
They help an editor and an agent check a file before a build. They do not
replace the Odin parsers.

The parsers are the source of truth. A schema cannot check a rule that needs
another file or a lookup, such as a bone parent that must exist or a rig art
sheet that must be in the pack. Where that happens, the rule is named in the
schema description and the parser still enforces it.

| Schema | Validates | Guide |
|---|---|---|
| `vec.schema.json` | `.vec.json` vector sheets | `docs/guides/vector_assets.md` |
| `rig.schema.json` | `.rig.json` rig sources | `docs/guides/vector_assets.md` |
| `song.schema.json` | `.song.json` tracker songs | `docs/guides/music.md` |
| `pack.schema.json` | `pack.json` source packs | `docs/guides/vector_assets.md` |

Each schema uses JSON Schema draft 2020-12 and has a relative `$id` such as
`vec.schema.json`.

The parser code is in `tools/assetlib/vector.odin`, `tools/assetlib/rig.odin`,
`tools/assetlib/song.odin`, `tools/assetlib/asset_pack.odin`, and
`tools/assetlib/palette.odin`. When a schema and a parser disagree, the parser
wins and the schema is wrong.

## Point an editor at a schema

Add a schema mapping to your editor settings. In VS Code, put this in
`.vscode/settings.json`:

```json
{
  "json.schemas": [
    {"fileMatch": ["assets/examples/source/**/*.vec.json"], "url": "./docs/schemas/vec.schema.json"},
    {"fileMatch": ["assets/examples/source/**/*.rig.json"], "url": "./docs/schemas/rig.schema.json"},
    {"fileMatch": ["assets/examples/source/**/*.song.json"], "url": "./docs/schemas/song.schema.json"},
    {"fileMatch": ["assets/examples/source/**/pack.json"], "url": "./docs/schemas/pack.schema.json"}
  ]
}
```

The `url` is relative to the workspace folder. The patterns point at source
paths only. `assets/examples/pack/` is generated output, so do not validate it as
source; the compiled rigs there do not match the source schemas.

Do not add a `$schema` key to a source file. The strict parsers reject an
unknown field, so the file would stop loading.

## Check the schema files

Run this after you edit a schema:

```sh
jq empty docs/schemas/*.schema.json
```

That checks JSON syntax only. The Odin parsers are the real check.
`make assets` parses every source, `make check-tracks` parses every song, and
`make check-assets` checks the built pack.

## Limits

- A rule that compares two files, or two unrelated fields, is not expressible.
  Examples: a rig bone parent must exist, a song cell instrument must be at or
  below the instrument count, and atlas padding must be less than half the
  shorter side. Each such rule is named in the field description.
- A group may nest up to 32 levels in a vector sheet. JSON Schema cannot cap
  recursion depth, so the schema does not express the limit.
- Duplicate JSON object keys are an error in the rig, song, and audio parsers.
  JSON Schema cannot see duplicate keys, so an editor check cannot catch them.
- The palette file is not covered by these schemas. The palette parser in
  `palette.odin` is the only description of that format.
- An output sheet has one part at pack load, not at sheet parse. The vector
  schema still requires one part when `output` is set, which matches the pack
  rule.
