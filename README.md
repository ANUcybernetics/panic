# PANIC!: **P**layground **A**i **N**etwork for **I**nteractive **C**reativity

_PANIC!_ is an interactive installation where **you** can play with feedback
loops of generative AI models hooked end-to-end. As well as generating
intriguing text, images and audio, PANIC explores how different ways of
connecting these models up can give rise to different patterns of outputs,
emergent behaviours, recurring patterns, and degenerate cases. Today, the low
barrier to entry in generative AI model platforms (in terms of cost, time, and
knowledge) means that more and more of us are using them. But just because we
_can_ put our text/images/audio into these models and have them provide new
text/images/audio in return, does it mean that we _should_?

## Setup

It's a standard [AshPhoenix](https://hexdocs.pm/ash_phoenix/) and LiveView app,
so all those guides should help you out.

It encrypts the API tokens in its database, so it needs a key, which goes in an
untracked `mise.local.toml`. There's no self-registration, so the setup makes
your account from `PANIC_CREATE_USER`:

```bash
mise set --file mise.local.toml PANIC_CLOAK_KEY="$(openssl rand -base64 32)"
PANIC_CREATE_USER="you@example.com:a-long-password" mise exec -- mix setup
mise exec -- mix phx.server   # http://localhost:4010
```

## Usage

### Running an installation

The physical displays are web kiosks that boot straight into their watcher URL.
Start and stop all of them at once from a machine on the tailnet:

```bash
./kiosk/kiosk.sh status
./kiosk/kiosk.sh stop     # blank the displays
./kiosk/kiosk.sh start
```

Stop them when an installation is finished for a while. Each running kiosk holds
a websocket open to the server, and that traffic keeps the Fly machine awake
around the clock even when no run is going. With the kiosks stopped, the machine
stops by itself within a few minutes and starts again on the next visit. The
kiosks stay on the tailnet either way and rejoin by themselves after a power
cycle.

See [`docs/birch-setup.md`](docs/birch-setup.md) for running the Birch Level 3
installation specifically, and [`kiosk/README.md`](kiosk/README.md) for building
a new kiosk.

### JSON API

Admins can drive PANIC! over a [JSON:API](https://jsonapi.org) at `/api`: create
and edit networks and installations, start and stop runs, and read invocations.
Mint a key on the admin page (`/admin`) and send it as a bearer token. The full
reference is at `/api/swaggerui`.

```bash
curl -H "Authorization: Bearer $PANIC_API_KEY" https://panic.fly.dev/api/networks

curl -X PATCH -H "Authorization: Bearer $PANIC_API_KEY" \
  -H "Content-Type: application/vnd.api+json" \
  -d '{"data": {"attributes": {"input": "a cat on a mat"}}}' \
  https://panic.fly.dev/api/networks/1/start_run
```

## Glossary

Inside the codebase here's a (domain) glossary to help you figure out what's
going on:

- **model**: a particular AI model (e.g. _Stable Diffusion 3_, _GPT-5 Chat_)
- **platform**: model-hosting cloud platform (e.g.
  [Replicate](https://replicate.com), [OpenAI](https://openai.com),
  [Gemini](https://gemini.google.com/))
- **network**: a specific network (i.e. cyclic graph) of models, designed so
  that the output of one is fed as input to the next
- **invocation**: a specific "inference" event for a single model; includes both
  the input (prompt) and the output (prediction) along with some other metadata
- **run**: a specific sequence of predictions starting from an initial prompt
  and following the models in a network
- **watcher**: a display (either TV/computer or Vestaboard split-flap display)
  which shows "live" updates of the stream of invocations coming out of the run
- **installation**: a specific configuration of watchers (probably representing
  a physical install, but not necessarily)

## About the School of Cybernetics

At the School of Cybernetics we love thinking about the way that feedback loops
(and the connections between components in general) define the behaviour of the
systems in which we live, work and create. That interest sits behind the design
of PANIC as a tool for making (and breaking!) networks of hosted Creative AI
models.

## Documentation

- [Birch setup](docs/birch-setup.md)
- [Testing with dummy models](docs/testing_with_dummy_models.md)

## Author

[Ben Swift](https://github.com/benswift)

## Licence

[MIT](https://opensource.org/licenses/MIT)
