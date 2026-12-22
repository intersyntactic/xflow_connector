# xflow's connector

xflow is a reading app on the iPad. Select a passage, ask about it, and the
agent's reply streams into the margin, with the passage and the section it
sits in as context.

```
iPad ──▶ xflow-relay ──▶ logbook ──▶ docking station ──▶ trajectory ──▶ flight director ──▶ web request driver ──▶ xflow's server ──▶ iPad
         (checks the                                                      (grants each       (sends what was        (holds the iPad's
          signature,                                                       piece and post     granted)               stream open)
          translates)                                                      against xflow's
                                                                           shapes)
```

## The packages

| Package | Folder | Holds |
|---|---|---|
| `is_xflow_relay` | `packages/relay` | The `xflow-relay` program: each margin message's device signature checked, and the message made something said to the agent. [Its README](packages/relay/README.md). |
| `is_xflow_vocabulary` | `packages/vocabulary` | What the iPad, the relay and the server agree on, and xflow's post shapes. [Its README](packages/vocabulary/README.md). |

## Checking it

```
dart pub get
dart analyze --fatal-infos
(cd packages/relay && dart test)
(cd packages/vocabulary && dart test)
```

Each package is tagged `<package>-v<version>`.
