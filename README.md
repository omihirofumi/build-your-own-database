# Build Your Own Database

A database implementation in Zig, following the [Build Your Own Database](https://build-your-own.org/database/00a_overview) tutorial.

## Overview

### What Are We Building?

This project implements a simple database from scratch. Traditional databases like MySQL, PostgreSQL, and SQLite share three key properties:

- **Durability**: Data is persisted to disk and survives crashes
- **Scalability**: Disk-based storage handles datasets larger than available memory
- **Independence**: Implemented from scratch, not as a wrapper over another database

### Why Not Just Use Files?

Regular files don't guarantee data persistence across crashes. Databases solve this with two mechanisms:

1. **`fsync`**: A system call that forces the OS to flush buffered writes to the actual storage device, ensuring data is physically written
2. **Atomicity**: Operations either complete fully or are fully rolled back — no partial writes

### Indexing Data Structures

Databases must balance query accuracy and performance. This leads to two architectures:

| | OLTP | OLAP |
|---|---|---|
| **Examples** | MySQL, PostgreSQL, SQLite | ClickHouse, DuckDB |
| **Workload** | Transactional (small data, low latency) | Analytical (large data, aggregations) |
| **Storage** | Row-based | Column-based |
| **Index Structure** | B+Tree or LSM Tree | Limited indexing |

This project implements an **OLTP-style** database using a **B+Tree** data structure, optimized for:
- Disk-based random access
- Low-latency point and range queries

### Key-Value Interface

SQL is just a user interface — it's not fundamental to database architecture. The foundation is a simpler **Key-Value (KV)** interface:

```
Get(key)          → value
Set(key, value)
Del(key)
Seek(key)         → iterator for range queries
```

Relational databases are built on top of KV-like interfaces called **Storage Engines**. This project builds that storage engine layer first.

## Architecture

```
┌─────────────────────────────────┐
│          SQL Interface          │  ← future
├─────────────────────────────────┤
│      Relational Layer (Tables)  │  ← future
├─────────────────────────────────┤
│    Key-Value Store Interface    │  ← this project
├─────────────────────────────────┤
│         B+Tree on Disk          │  ← this project
├─────────────────────────────────┤
│     Page / File Management      │  ← this project
└─────────────────────────────────┘
```

## Project Structure

```
src/
  main.zig    — entry point and CLI
  kv.zig      — key-value store interface and implementation
  btree.zig   — B+Tree data structure (future)
  page.zig    — page/file management (future)
build.zig     — Zig build configuration
```

## Building

```sh
zig build
```

## Running

```sh
zig build run
```

## Testing

```sh
zig build test
```

## References

- [Build Your Own Database](https://build-your-own.org/database/00a_overview)
- [B+Tree Visualization](https://www.cs.usfca.edu/~galles/visualization/BPlusTree.html)