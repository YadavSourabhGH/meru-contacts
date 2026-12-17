# Skills installed for Contacts Manager

Installed on 17 December 2026 into `/Users/sourabhyadav/.codex/skills/` using the Codex skill-installer helper. All 17 skills are user-level installations and will be available on the next turn. These are agent guidance packages; Flutter SDK and application dependencies have not been installed by this task.

## Installed skills

| Skill | Assignment use | Source |
| --- | --- | --- |
| `flutter-apply-architecture-best-practices` | Layer separation, repositories, DI, testable boundaries | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-apply-architecture-best-practices) |
| `flutter-build-responsive-layout` | Small screens, rotation, flexible layouts | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-build-responsive-layout) |
| `flutter-fix-layout-issues` | Long names, text scaling, overflow fixes | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-fix-layout-issues) |
| `flutter-implement-json-serialization` | Typed API DTOs and JSON mapping | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-implement-json-serialization) |
| `flutter-setup-declarative-routing` | List/detail/create/edit routes | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-setup-declarative-routing) |
| `flutter-use-http-package` | REST patterns if choosing the assignment-approved `http` alternative | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-use-http-package) |
| `flutter-add-widget-test` | Required key-screen widget tests | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-add-widget-test) |
| `flutter-add-integration-test` | Optional end-to-end CRUD and connectivity walkthrough | [Flutter](https://github.com/flutter/agent-plugins/tree/0ffe36981289c0c551426036efe4b0c72cd8717d/skills/flutter-add-integration-test) |
| `dart-add-unit-test` | Repository, use-case, sync and failure tests | [Dart](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills/dart-add-unit-test) |
| `dart-collect-coverage` | Measure and report actual data/domain coverage | [Dart](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills/dart-collect-coverage) |
| `dart-generate-test-mocks` | Mockable remote and connectivity boundaries | [Dart](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills/dart-generate-test-mocks) |
| `dart-run-static-analysis` | Analyzer configuration and diagnostics | [Dart](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills/dart-run-static-analysis) |
| `dart-fix-runtime-errors` | Investigate runtime failures and edge cases | [Dart](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills/dart-fix-runtime-errors) |
| `dart-resolve-package-conflicts` | Resolve SDK/code-generator/dependency compatibility | [Dart](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills/dart-resolve-package-conflicts) |
| `dart-write-documentation` | Explain implementation choices and public contracts | [Dart](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills/dart-write-documentation) |
| `flutter-expert` | Riverpod/Bloc, GoRouter, widget patterns, performance | [Jeff Allan](https://github.com/jeffallan/claude-skills/tree/b93fbf264e79fdd16964494a4e4452e73de15756/plugin/skills/flutter-expert) |
| `flutter-drift` | SQLite tables, reactive queries, transactions, migrations, database tests | [MADTeacher](https://github.com/madteacher/mad-agents-skills/tree/2fb67e384c6d91f32025bd96400d33b73f21bdc7/flutter-drift) |

## Selection and provenance

The set covers the assignment's engineering requirements, with 15 skills from the Flutter/Dart organizations and two focused community skills. Sources were checked through GitHub repository metadata and skill content; installations were pinned to the revisions linked above. A lower-signal Riverpod-only result was omitted because `flutter-expert` already includes Riverpod references. Existing skills were not overwritten.

Already available supporting skills include `write-spec`, `testing-strategy`, `code-review`, `debug`, `documentation`, `accessibility-review`, and `ui-ux-pro-max`; installing duplicate copies was unnecessary. `write-spec` was used to structure [PRD.md](PRD.md).

## Applying these skills

Use only the skills relevant to the current implementation step. The assignment and [PRD.md](PRD.md) determine the architecture and scope:

- Use Riverpod or Bloc/Cubit as required by the assignment; a generic ChangeNotifier example does not override that requirement.
- Keep the required domain layer even when a general architecture skill calls it optional.
- Keep all HTTP and database logic outside widgets, including when a skill shows a simpler direct-widget example.
- The proposed PRD uses Dio. The installed `http` skill is an alternative reference, not a reason to add a second client.
- Choose one mocking approach; generated mocks are optional when mocktail is sufficient.
- Follow documentation compatible with the project's pinned SDK/packages; validate example code against those versions.
- Give offline durability, sync ordering, meaningful tests, and the README priority over optional integrations or visual extras.

The application was subsequently implemented; see [README.md](README.md) for setup, tests, and the GitHub Actions APK workflow.
