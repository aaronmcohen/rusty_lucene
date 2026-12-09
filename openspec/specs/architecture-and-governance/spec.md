# Architecture and Governance Specification

## Purpose
Establishes the non-negotiable architectural, licensing, testing, documentation, and workflow standards for the `rusty_lucene` mono-repo.

## Requirements

### Requirement: Lucene API Compatibility and Rust Idioms
All Rust crates SHALL adopt idiomatic Rust best practices while maintaining 100% signature and behavioral compatibility with upstream Apache Lucene interfaces.

#### Scenario: Porting a Lucene package component
- **GIVEN** an upstream Apache Lucene component in `references/`
- **WHEN** the component is ported to a Rust crate using Rusty Lucene naming conventions
- **THEN** all public APIs match the original Lucene signatures and runtime behavior

### Requirement: Three-Tier Mono-Repo Structure
The repository SHALL be organized into Rust crates, Java JNI packages, and Java compatibility packages alongside `education/` and `references/` root directories.

#### Scenario: Validating repository layout
- **GIVEN** the project root directory
- **WHEN** inspecting the mono-repo structure
- **THEN** Rust crates and Java JNI packages use Rusty Lucene naming conventions
- **AND** Java compatibility packages use original Apache Lucene naming conventions
- **AND** `education/` contains introductory computer-science-level code explanations
- **AND** `references/` contains git submodules of the upstream source code

### Requirement: Strict Test-Driven Development (TDD)
All feature development SHALL follow a strict Red-Green-Refactor TDD workflow with explicit user approval of tests prior to implementation.

#### Scenario: Implementing a new feature
- **GIVEN** an approved change specification
- **WHEN** beginning implementation
- **THEN** unit tests MUST be written first and approved by the user
- **AND** tests MUST fail prior to writing implementation code

### Requirement: Unmodified Upstream Compatibility Testing
The Java compatibility layer SHALL be validated by executing original Apache Lucene unit tests without modification.

#### Scenario: Verifying Java compatibility layer
- **GIVEN** original Lucene unit tests from `references/`
- **WHEN** copied into the Java compatibility sub-projects and executed
- **THEN** all tests pass without modifying the test source code

### Requirement: Documentation-First and Root Compliance Files
Every public interface SHALL be documented and tested before merge, and standard governance and license files MUST exist at the repository root.

#### Scenario: Pre-merge documentation and compliance check
- **GIVEN** a pending change ready for merge
- **WHEN** running documentation and compliance checks
- **THEN** the root directory contains `README.md`, `LICENSE` (Apache License 2.0), `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `SECURITY.md`, and `CHANGELOG.md`
- **AND** no public interfaces lack documentation
- **AND** all markdown and doc files pass link checking and spell checking

### Requirement: Observability and GitHub Pages Generation
The system SHALL expose text I/O and structured logging for debuggability and generate complete documentation for GitHub Pages.

#### Scenario: Building observability and site artifacts
- **GIVEN** the project codebase and documentation
- **WHEN** building the project and documentation targets
- **THEN** components emit structured logs and support text I/O inspection
- **AND** a complete GitHub Pages documentation site is generated

### Requirement: Semantic Versioning and Breaking Change Alignment
All sub-projects SHALL follow `MAJOR.MINOR.PATCH` semantic versioning with explicit cross-sub-project version alignment and migration plans for breaking changes.

#### Scenario: Introducing a breaking change or dependency update
- **GIVEN** a change that alters public APIs or updates shared dependencies
- **WHEN** preparing a release
- **THEN** cross-sub-project version alignment is explicitly declared
- **AND** a migration plan is provided and documented in the release notes

### Requirement: Local Makefile Orchestration
All top-level build, test, and verification workflows SHALL execute locally via a root `Makefile` without depending on GitHub Actions.

#### Scenario: Running top-level project tasks
- **GIVEN** a local developer environment
- **WHEN** invoking build, test, or lint targets
- **THEN** all orchestration executes directly through the root `Makefile`

