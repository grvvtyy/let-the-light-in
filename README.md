# Let the light in

A stained glass window, painted by your friends.

You open a window in your name and share its link. Each friend paints a pane, adds a few words, and light turns the painting into cut glass. Everyone sees the glass. Only you can read the words.

## How it works

- **The glass** is drawn in real time with WebGL2 shaders, with no library: the rose window, the lead, the relief of each piece and the light behind it are all computed. The window is cut once into textures, so the camera can move through it smoothly.
- **The painting** is a free canvas. Its strokes are sampled by a Voronoi pattern, which becomes the pieces of glass.
- **The light** changes with every move: low sun, passing sun, a cloud moving away, sun through leaves.
- **The data** lives in a Postgres database (Supabase). The site cannot read the tables. It can only call a few functions, and the words are returned only with the owner's private key, which is stored as a hash. See [`supabase/schema.sql`](supabase/schema.sql).

## Files

| File | What it is |
| --- | --- |
| `index.html` | The whole site: page, shaders and logic |
| `supabase/schema.sql` | Tables, access rules and functions |
| `preview.jpg` | The image shown when a link is shared |
| `fonts/` | Pinyon Script and Tenor Sans, both under the SIL Open Font License |

Idea and art direction by [grvvtyy](https://github.com/grvvtyy). Code written with Claude.
