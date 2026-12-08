# Project Overview

**Autonomous Multi-Party Negotiation and Settlement Platform** is a portfolio project that shows how AI agents can negotiate a B2B deal for two companies without ever being able to commit either company to something it did not authorize.

## The problem

An AI agent that acts for a company can be pressured, tricked, or prompt-injected into accepting a price or terms the owner never authorized. A prompt that says "never exceed the budget" is not a security boundary.

## The solution

Two independent LLM agents (Buyer and Seller) negotiate through n8n workflows. Each side's private mandate (price limit, quantity range, delivery window, payment terms, acceptable grades) lives in PostgreSQL. Every offer and every acceptance is checked in SQL against the real mandate before it is recorded. A neutral Arbiter proposes terms when the parties stall; a proposal binds nobody unless both parties accept and each acceptance is re-checked. Unsafe or ambiguous cases go to a human.

## What it demonstrates

* Multi-agent orchestration in n8n with a database-controlled loop
* Database-enforced authorization for LLM agents (SECURITY DEFINER functions, least-privilege runtime role)
* Prompt-injection and manipulation resistance by design (information barriers, untrusted-text wrapping, authorization-key tripwires)
* Race-safe, idempotent settlement with an immutable audit trail
* A repeatable deterministic benchmark (15 scenarios) alongside honest, labeled LLM observations

## Historical results (developer-confirmed)

121 PASS / 0 FAIL, 15/15 scenarios, 0 mandate violations. See [QA_AND_TESTING.md](QA_AND_TESTING.md).

## Scope and honesty

A portfolio demonstration with synthetic data. It is not described, and must not be described, as a production deployment or a client delivery. Limitations are listed in [LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md](LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md).

## Technology

n8n (orchestration), Supabase PostgreSQL 17 (all binding logic in SQL functions), Groq `openai/gpt-oss-120b` (runtime LLM, configurable), SQL test and benchmark suite.
