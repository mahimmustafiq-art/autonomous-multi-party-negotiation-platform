# Artifact Manifest

Status: Public documentation and diagram repository inventory

Last reviewed: 2026-12-11

## Repository scope

The current public repository contains documentation, diagram source files,
rendered diagram assets, and project reference materials.

It does not currently contain tracked SQL implementation files or n8n
workflow JSON exports.

## Historical execution evidence

The following results are historical evidence supplied by the project owner.
They were not rerun during repository professionalization.

- 121 PASS / 0 FAIL
- 15/15 scenarios
- 0 mandate violations

No Supabase or live n8n integration tests were rerun for this update.

See [TEST_EVIDENCE.md](TEST_EVIDENCE.md),
[BENCHMARK_REPORT.md](BENCHMARK_REPORT.md), and
[QA_AND_TESTING.md](QA_AND_TESTING.md).

## Documentation

The repository includes documentation covering:

- Project overview and original architecture
- System architecture and negotiation logic
- Database design and relationships
- Agent responsibilities and workflow design
- Setup, configuration, and deployment guidance
- Security, privacy, and sanitization
- Testing strategy and historical evidence
- Settlement, maintenance, and troubleshooting
- Project handoff and limitations

Primary entry points:

- [README.md](README.md)
- [PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md)
- [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md)
- [SETUP_GUIDE.md](SETUP_GUIDE.md)
- [SOURCE_INVENTORY.md](SOURCE_INVENTORY.md)
- [DIAGRAM_INDEX.md](DIAGRAM_INDEX.md)

## Diagrams

Diagram source files (`.mmd`) and rendered assets (`.png`, `.svg`)
are stored in the repository root.

See [DIAGRAM_INDEX.md](DIAGRAM_INDEX.md) for the diagram inventory.

## Reference materials

The repository also contains:

- Buyer and seller reference documents
- Original-to-public artifact mapping
- Original and public source checksum records
- Architecture and workflow reference documentation

## Exclusions and limitations

- SQL implementation and SQL test files are not present in the current
  tracked public repository.
- n8n workflow JSON exports are not present in the current tracked
  public repository.
- Historical SQL and workflow descriptions in documentation describe
  the project design or historical implementation context; they are
  not evidence that those implementation files are currently published.
- Historical execution results must not be interpreted as fresh test runs.
- Documentation and diagrams do not establish a currently active
  Supabase or n8n deployment.
