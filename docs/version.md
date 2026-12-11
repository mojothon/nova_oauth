# Version compatibility

nova_oauth `0.3.0` targets the Nova `5.0.2` framework line and the Mojo `1.2`
toolchain. This is the same dependency set used by `nova_starter` `0.6.0` and
`nova-demo`, so the three projects can share one `mojo-force` environment.

| Component | Required range | Notes |
| --- | --- | --- |
| Nova | `>=5.0.2,<6` | `nova.mojoc` is precompiled with Mojo 1.2.0 |
| Mojo | `>=1.2.0,<1.3` | Older `<1.1` pins have no overlap with Nova 5.0.2 run pins |
| flare | `>=0.4.2,<0.5` | Nova 5.0.2 host/run dependency |
| json | `>=0.2.1,<0.3` | Nova 5.0.2 host/run dependency |
| max | `>=26.5.0,<27` | Nova's public closure references `max.pipelines` |
| Python | `3.14.*` | Linked as `libpython3.14` by the Mojo build; 3.14.11 verified |
| bcrypt | `>=5.0.0,<6` | Client-secret / password hashing |
| jinja2 | `>=3.1.6,<4` | Runtime dependency |

Both pins live in **two** places — `pixi.toml` (development) and
`src/recipe.yaml` (`requirements.run` + `requirements.host`, the published
package). Change both together: the recipe is what consumers actually install,
and the `host` requirements must be present so `mojo precompile nova_oauth
-I ${PREFIX}/lib/mojo` can resolve every `.mojoc` dependency.

## History

| nova_oauth | Nova | Mojo | Status |
| --- | --- | --- | --- |
| `0.3.0` | `>=5.0.2,<6` | `>=1.2.0,<1.3` | current |
| `0.2.0` | `>=5.0.0,<6` | `>=1.0.0,<1.1` | superseded |
| `0.1.0` | `>=0.12.0,<0.13` | — | deprecated |

For the full change history, see the [CHANGELOG](../CHANGELOG.md).
