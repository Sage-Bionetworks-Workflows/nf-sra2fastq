# Sage-Bionetworks-Workflows/nf-sra2fastq: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0dev - [unreleased]

Initial release of Sage-Bionetworks-Workflows/nf-sra2fastq, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- Per run: `vdb-validate` on the `.sra`, `sra-stat` for its spot and base counts, nf-core's `sratools/fasterqdump` module (`--split-files --include-technical`, then `pigz`), and a check that the FASTQs, one per read in the spot, hold those counts before they are published.
- `manifest/fastq.csv`: run, read, file name, mean read length, MD5 and size of each FASTQ.
- `test` profile on `SRR24445617` (12 MB, two reads) and `SRR40750640` (2.8 MB, 10x run with I1, R1 and R2) and `test_full` profile on `SRR22257131` (3.3 GB), all from SRA's public bucket.

### `Fixed`

### `Dependencies`

### `Deprecated`
