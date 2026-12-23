# DP-2301: wheel version from the build id, and an early version check

Jira: [DP-2301](https://movai.atlassian.net/browse/DP-2301). Related: DP-2302, DP-2303, DP-849.
Status: design, waiting for approval.

## Why

`ros-workflow.yml@v3` builds the `.deb` as `<version>-<build_version>`. `mobros raise`
increments `<build_version>` in `package.xml` on every deploy, so debs never collide.
The Python wheel takes only `<version>` (catkin `setup.py` stub). After the first deploy
of a given `<version>`, every deploy uploads the same wheel version again, and
`pypi-integration` refuses it with `400 Bad Request`. Developers did nothing wrong. The
pipeline caused the collision.

There is a second gap that the wheel shares with debs and release tags. Each deploy
branch (`main`, `releases/**`) keeps its own `<build_version>` counter. If two deploy
branches have the same `<version>`, their counters produce the same `X.Y.Z-N`, and the
release tag, the `.deb` and the wheel all collide. That is a developer mistake (for
example, cutting a release branch without bumping `<version>`). Today nothing reports
it, and the deploy fails late, sometimes after it has already published something.

## Goals

1. The wheel version is `X.Y.Z.N`, the same numbers as the deb `X.Y.Z-N`
   (`<version>` and `<build_version>`). PEP 440 accepts a 4-part release segment.
2. Before any upload, a version check stops the run if:
   - (a) the version this run will publish already exists as a GitHub release tag
     (`X.Y.Z-N`) or as a wheel (`X.Y.Z.N`) in `pypi-integration`, or
   - (b) another deploy branch has the same `<version>` in the main `package.xml`.
3. Report the failure where the developer looks:
   - PR runs (`deploy: 'false'`): a failing check with an `::error::` annotation that
     names the cause and the fix (for example, "releases/2.3.0 also has version
     2.3.0: bump `<version>` on this branch").
   - Deploy runs (push to a deploy branch): the same `::error::`, plus a Slack
     message, because a branch cut or a direct push has no PR.
4. PR builds still upload wheels to `pypi-experimental`, as `X.Y.Z.N.dev<run_id>`, so
   they never take the version of the next deploy (DP-849).
5. The `pypi-integration` upload moves out of Build into Publish. It runs once, after
   the tests, just before the version commit and the release tag. Without this, a
   deploy that fails in Test leaves `X.Y.Z.N` in `pypi-integration` with `N` never
   committed, and check (a) would then block every later deploy on that branch and
   blame the developer. This covers the integration part of DP-2302.

## Non-goals

- Changing the versioning scheme. It stays `X.Y.Z` plus a build id that the pipeline
  owns.
- One build counter shared across branches. It would hide a branch conflict instead of
  reporting it.
- The rest of DP-2302: the `pypi-experimental` upload stays in Build (that repository
  accepts a re-upload), and the credentials clean-up is not part of this work.
- Two deploys at the same time on one branch. Both compute the same `N` before either
  commits it. This is a known limit: callers prevent it with a `concurrency:` group
  (movai_task_manager has `concurrency: ${{ github.repository }}`), and
  `docs/workflows.md` will recommend one.
- Changes in caller repos. Callers keep their catkin `setup.py` stubs as they are.

## Anti-goals

- `twine upload --skip-existing`: the run turns green while `pypi-integration` keeps
  the old wheel.
- PR comments as the only signal: they are easy to ignore and need extra permissions.
  A failing check blocks the merge.
- A check that passes and gives a false sense of safety. The PR check is a snapshot:
  two PRs can pass and then collide. The deploy check is the one that protects the
  repository; the PR check gives early feedback only.

## Constraints

- Version logic does not go into inline scripts in the workflow. It goes into
  `MOV-AI/integration-pipeline-ci-scripts` as a generic `integration-pipeline`
  command with unit tests, and the workflow calls that command. Simple glue can stay
  as bash in the workflow.
- `package.xml` `<version>` must stay `X.Y.Z` (catkin_pkg validates it), so the
  build id cannot be appended there.
- `mobros raise` (2.1.1.6) runs a bash script from the build image that increases the
  committed `<build_version>`. As far as we could see, it does not look at tags or the
  index, so it cannot skip a used `N`. The builder should confirm this in the image.
- Deploy branches come from the caller. In movai_task_manager they are `main` and
  `releases/**` (`DeployOnMergeMain.yml`). The workflow cannot read the caller's
  `on.push.branches`.

## Approaches

- **A. Wheel `X.Y.Z.N` plus one version check on PR and deploy (picked).** It fixes the
  pipeline-caused collision and reports the developer-caused branch conflict early.
  Cost: a few GitHub API calls per run to read the other deploy branches.
- **B. One build counter shared across branches.** Rejected: two branches would take
  turns producing builds of the same `X.Y.Z` from different code.
- **C. Fix only the wheel version.** Rejected: branch conflicts would still fail late,
  as they do today for tags and debs.

Picked by the user on 2026-12-04, with the versioning kept as `X.Y.Z.buildID`.

## Design

### Wheel version

In the Build job, after `mobros raise` and after `python3 -m build --wheel`, rewrite
each built wheel to `X.Y.Z.N` (deploy) or `X.Y.Z.N.dev<run_id>` (PR). Rewriting the
built wheel works for every caller without changing their `setup.py`. The tool (for
example `wheel unpack` / edit `METADATA` and the `.dist-info` name / `wheel pack`) is
left to the builder, with these rules:

- Rewrite only the wheel version. The wheel's content does not change.
- On deploy, rewrite a wheel to `X.Y.Z.N` only when its version equals `<version>`
  exactly (the catkin stub case). A wheel whose `setup.py` sets its own version (like
  movai_vda5050 `1.0.2.post2`) keeps that version. *(Decided by Claude.)*
- On PRs, every wheel gets the `.dev<run_id>` suffix, including wheels with their own
  version (`1.0.2.post2.dev<run_id>`). *(Decided by Claude.)*

### Uploads

- Build: builds the wheels, uploads them to `pypi-experimental` (as today) and stores
  them in the `packages` artifact. It no longer uploads to `pypi-integration`.
- Publish (deploy only, after the tests): runs the version check, uploads the wheels
  to `pypi-integration` once (not once per matrix leg), then uploads the debs, commits
  the build id and creates the tag, as today. Where exactly the integration upload goes
  inside Publish is left to the builder, as long as it is after the check and runs
  once.

### Version check

A new generic `integration-pipeline` command (name left to the builder; not named
after this workflow). Inputs: the repository, the current branch, the deploy-branch
patterns, the versions to check, and the index URL. It reports each problem with a
message that names the cause and the fix, and exits non-zero if there is a problem.

- (a) Already published: `gh release view X.Y.Z-N` and the `pypi-integration`
  simple index page for each wheel version this deploy will upload, including wheels
  that keep their own version. Deploy runs only: a PR uploads only `.dev<run_id>`
  versions, so (a) has nothing real to check there. *(Decided by Claude.)*
- (b) Branch conflict: list the repository's branches that match the deploy-branch
  patterns, read the main `package.xml` on each one (other than the current branch),
  and compare `<version>`. On a PR, compare the PR head's `<version>` with the other
  deploy branches (other than the PR's base branch). PR and deploy runs.

The workflow runs the command once per run, not once per matrix leg. On deploy, it
runs before the first `pypi-integration` upload, the first deb upload and the tag.
On PRs it runs as an early step, so a branch conflict fails the PR quickly.

### Inputs

- `deploy_branches` (string, default `main,releases/**`): the patterns that the branch
  check reads.
- `slack_channel` (string, default `''`): Slack channel for deploy-run failures. Empty
  means no Slack message. The secret `slack_token_id` is already declared and not used
  today.

## Left to the builder

- The tool used to rewrite the wheel version.
- The command name and its options (generic, see the constraints).
- Where exactly the check step goes, as long as it is before the first upload and
  runs once per run.
- The Slack message format. Follow the existing `:x: CI: <repo> (<branch>) ...`
  messages in `#movai-projects`.
- `docs/workflows.md`: document the new inputs and the wheel version.
