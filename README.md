# Sage-Bionetworks-Workflows/nf-sra2fastq

## Introduction

**Sage-Bionetworks-Workflows/nf-sra2fastq** converts SRA `.sra` files to gzipped FASTQs, one per read in the spot, and checks every run before publishing it.

It reads each `.sra` wherever you point it: NCBI's `sra-pub-run-odp` Open Data bucket, a copy on your own bucket, or one staged out of Synapse with [nf-synapse](https://github.com/Sage-Bionetworks-Workflows/nf-synapse)'s SYNSTAGE. It never shells out to `prefetch`, so there is no SRA toolkit cache to configure and nothing is fetched outside the paths you give it.

The reason to convert rather than take ENA's prebuilt FASTQs is technical reads. ENA drops them; SRA's normalized runs keep them, and a 10x Multiome ATAC library is unusable without its 24 bp barcode read.

For each run, the pipeline:

1. Checks the `.sra` with `vdb-validate`.
2. Reads the run's spot and base counts from the `.sra` with `sra-stat`, and the number of reads in its spots with `vdb-dump`.
3. Converts it with nf-core's [`sratools/fasterqdump`](https://nf-co.re/modules/sratools_fasterqdump) module: `fasterq-dump --split-files --include-technical`, then `pigz`. Technical reads, such as single-cell barcode reads, are kept.
4. Checks that the run converted to one FASTQ per read in its spots, that each is a complete gzip stream holding the run's spots as reads, and that together they hold its bases. A run that fails stops the pipeline, and none of its files are published.
5. Publishes `fastq/<sample>_<n>.fastq.gz` for each read `n`, such as `_1` and `_2` for paired-end runs or `_1` to `_3` for a 10x run with its index read, and `fastq/<sample>.fastq.gz` for a run whose spots hold a single read. A run given a 10x library name is published as `fastq/<library>_S1_L00<lane>_<read>_001.fastq.gz` for Cell Ranger instead. Each file's mean read length, MD5 and size go in `manifest/fastq.csv`.

## Usage

> [!NOTE]
> If you are new to Nextflow and nf-core, please refer to [this page](https://nf-co.re/docs/get_started/environment_setup/overview) on how to set-up Nextflow. Make sure to [test your setup](https://nf-co.re/docs/get_started/run-your-first-pipeline) with `-profile test` before running the workflow on actual data.

Prepare a samplesheet with one row per run:

```csv title="samplesheet.csv"
sample,sra
SRR24445617,s3://sra-pub-run-odp/sra/SRR24445617/SRR24445617
```

`sample` is the run accession, which names the outputs. `sra` is the path or URL of the run's `.sra` file.

Three optional columns handle 10x libraries, where Cell Ranger reads the library name and each file's read identity from the file name rather than from a samplesheet:

| Column | |
|---|---|
| `library` | The 10x library this run belongs to. Requires `lane`. |
| `lane` | The lane number, from 1. |
| `reads` | Which read each FASTQ holds, in order, such as `I1,R1,R2`. Requires `library`. Left unset, the pipeline infers them from read length and stops rather than guess when that is ambiguous. |

[docs/usage.md](docs/usage.md) has worked examples of each.

Then run:

```bash
nextflow run Sage-Bionetworks-Workflows/nf-sra2fastq \
   -profile <docker/singularity/.../institute> \
   --input samplesheet.csv \
   --outdir <OUTDIR>
```

On Sage's Seqera Platform, use `-profile sage`. [docs/usage.md](docs/usage.md) describes the full Synapse round trip: SYNSTAGE, this pipeline, then SYNINDEX.

> [!WARNING]
> Please provide pipeline parameters via the CLI or Nextflow `-params-file` option. Custom config files including those provided by the `-c` Nextflow option can be used to provide any configuration _**except for parameters**_; see [docs](https://nf-co.re/docs/running/run-pipelines#using-parameter-files).

## Contributions and Support

If you would like to contribute to this pipeline, please see the [contributing guidelines](docs/CONTRIBUTING.md). For questions, please contact Richard Abdill or the Advanced Data Analytics team.

### Citations

This pipeline uses code and infrastructure developed and maintained by the [nf-core](https://nf-co.re) community, reused here under the [MIT license](https://github.com/nf-core/tools/blob/main/LICENSE).

> **The nf-core framework for community-curated bioinformatics pipelines.**
>
> Philip Ewels, Alexander Peltzer, Sven Fillinger, Harshil Patel, Johannes Alneberg, Andreas Wilm, Maxime Ulysse Garcia, Paolo Di Tommaso & Sven Nahnsen.
>
> _Nat Biotechnol._ 2020 Feb 13. doi: [10.1038/s41587-020-0439-x](https://dx.doi.org/10.1038/s41587-020-0439-x).
