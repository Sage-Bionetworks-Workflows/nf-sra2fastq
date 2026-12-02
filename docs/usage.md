# Sage-Bionetworks-Workflows/nf-sra2fastq: Usage

> _Documentation of pipeline parameters is generated automatically from the pipeline schema and can no longer be found in markdown files._

## Introduction

nf-sra2fastq converts `.sra` files you already have into checked FASTQs, one per read in the spot. It does not download runs from NCBI; use [nf-core/fetchngs](https://nf-co.re/fetchngs) for that.

## Samplesheet input

The samplesheet is a CSV with a header row and one row per SRA run:

```bash
--input '[path to samplesheet file]'
```

```csv title="samplesheet.csv"
sample,sra
SRR24445617,s3://my-bucket/synstage/syn78553410/SRR24445617.sra
SRR22257131,s3://my-bucket/synstage/syn78525601/SRR22257131.sra
```

| Column    | Description                                                                                                                               |
| --------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `sample`  | The run accession. It names the outputs (`<sample>_1.fastq.gz`, `<sample>_2.fastq.gz`, ...) and must be unique.                           |
| `sra`     | Path or URL of the run's `.sra` file: SRA's normalized run file, as served at `https://sra-pub-run-odp.s3.amazonaws.com/sra/<run>/<run>`. |
| `library` | Optional. The 10x library the run belongs to, which publishes it under 10x's filenames. Runs of one library share the name.               |
| `lane`    | Required with `library`. The run's lane number, which separates the runs of a library.                                                    |
| `reads`   | Optional. The identity of each read, in the order the `.sra` stores them, such as `I1,R1,R2`. Only for rows with a `library`.             |

`fasterq-dump --split-files --include-technical` writes one FASTQ per read in the spot, technical reads included, so a 10x run stored with its index read gives `_1` (I1), `_2` (R1, barcode and UMI) and `_3` (R2, cDNA). The files follow the order of the reads in the `.sra`, which is the order the submitter used, so `_1` is not always R1; the `ReadLength` column of `manifest/fastq.csv` tells them apart.

A run whose spots hold a single read gives one unnumbered `<sample>.fastq.gz`, the name `fasterq-dump` writes for it. `SRA_STAT` reads the number of reads in the spot from the `.sra`, so the pipeline knows which of the two shapes to expect before it converts the run.

## 10x libraries

Cell Ranger and Cell Ranger ARC read the library name and the read's identity out of the FASTQ's name, so they cannot take `<sample>_1.fastq.gz`. Give a run a `library` and a `lane` and it is published as `<library>_S1_L00<lane>_<read>_001.fastq.gz` instead, where `<read>` is `R1`, `R2`, `R3`, `I1` or `I2`:

```csv title="samplesheet.csv"
sample,sra,library,lane
SRR28237197,s3://my-bucket/synstage/syn1/SRR28237197.sra,E59_GEX,1
SRR28237198,s3://my-bucket/synstage/syn2/SRR28237198.sra,E59_GEX,2
```

One library is often several runs, one per lane, so rows share a `library` and differ in `lane`. Rows without a `library` keep the read numbers, so a samplesheet can hold both kinds.

Which read is which follows from the run's read layout, which `SRA_STAT` reads from the `.sra`: the biological reads carry the sequence, and among the technical reads a barcode read is 16 to 32 bp and an index read 6 to 12 bp. Three shapes resolve:

| Library            | Reads in the spot                                               | Published as                         |
| ------------------ | --------------------------------------------------------------- | ------------------------------------ |
| 3' GEX             | an index read, a barcode and UMI read, and the cDNA read        | `I1`, `R1`, `R2`                     |
| 3' GEX, dual index | a barcode and UMI read, the cDNA read and two index reads       | `R1`, `R2`, `I1`, `I2`               |
| Multiome ATAC      | two genomic reads around a 24 bp barcode read and an index read | `R1`, `R2` (the barcode), `I1`, `R3` |

A dual-index run's index reads are published as `I1` and `I2` in the order the spot stores them.

A layout that does not resolve stops the pipeline rather than guessing, because Cell Ranger accepts a mislabelled barcode read and quietly produces a wrong result. A run stored unusually, such as a GEX run whose first two reads are both 150 bp, needs its reads named in the samplesheet:

```csv title="samplesheet.csv"
sample,sra,library,lane,reads
SRR28982144,s3://my-bucket/synstage/syn3/SRR28982144.sra,E59_GEX,1,"I1,R1,R2"
```

`reads` lists the reads in the order the `.sra` stores them, which is the order `fasterq-dump` numbers them.

## Converting `.sra` files registered in Synapse

On Sage's Seqera Platform, a Synapse round trip is three runs in the same workspace:

1. **Stage.** Run [nf-synapse](https://github.com/Sage-Bionetworks-Workflows/nf-synapse) with `--entry synstage` and `--input` a samplesheet whose `sra` column holds `syn://<synID>` URIs. It downloads each file into the workspace's bucket and writes the same samplesheet with `s3://` paths, by default under `synstage/` next to the input.
2. **Convert.** Run this pipeline with `-profile sage`, `--input` the staged samplesheet, and `--outdir` a prefix in the workspace's `-tower-bucket` (not `-scratch`, which deletes files after 30–90 days).
3. **Index.** Run nf-synapse with `--entry synindex`, `--s3_prefix <outdir>/fastq/` and `--parent_id` the Synapse folder for the FASTQs. SYNINDEX recreates the bucket's folder structure under that folder.

SYNSTAGE and SYNINDEX need a Synapse personal access token as the `SYNAPSE_AUTH_TOKEN` workspace secret. This pipeline does not touch Synapse.

### Resources

`fasterq-dump` writes each run uncompressed, plus temporary files, before `pigz` compresses it: a 36 GB scRNA-seq `.sra` expands to about 460 GB of FASTQ, so it needs several hundred GB of task disk. `SRATOOLS_FASTERQDUMP` uses nf-core's `process_medium` label (6 CPUs, 36 GB).

## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run Sage-Bionetworks-Workflows/nf-sra2fastq --input ./samplesheet.csv --outdir ./results  -profile docker
```

This will launch the pipeline with the `docker` configuration profile. See below for more information about profiles.

Note that the pipeline will create the following files in your working directory:

```bash
work                # Directory containing the nextflow working files
<OUTDIR>            # Finished results in specified location (defined with --outdir)
.nextflow_log       # Log file from Nextflow
# Other nextflow hidden files, eg. history of pipeline runs and old logs.
```

If you wish to repeatedly use the same parameters for multiple runs, rather than specifying each flag in the command, you can specify these in a params file.

Pipeline settings can be provided in a `yaml` or `json` file via `-params-file <file>`.

> [!WARNING]
> Do not use `-c <file>` to specify parameters as this will result in errors. Custom config files specified with `-c` must only be used for [tuning process resource specifications](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines), other infrastructural tweaks (such as output directories), or module arguments (args).

The above pipeline run specified with a params file in yaml format:

```bash
nextflow run Sage-Bionetworks-Workflows/nf-sra2fastq -profile docker -params-file params.yaml
```

with:

```yaml title="params.yaml"
input: './samplesheet.csv'
outdir: './results/'
<...>
```

You can also generate such `YAML`/`JSON` files via [nf-core/launch](https://nf-co.re/launch).

### Updating the pipeline

When you run the above command, Nextflow automatically pulls the pipeline code from GitHub and stores it as a cached version. When running the pipeline after this, it will always use the cached version if available - even if the pipeline has been updated since. To make sure that you're running the latest version of the pipeline, make sure that you regularly update the cached version of the pipeline:

```bash
nextflow pull Sage-Bionetworks-Workflows/nf-sra2fastq
```

### Reproducibility

It is a good idea to specify the pipeline version when running the pipeline on your data. This ensures that a specific version of the pipeline code and software are used when you run your pipeline. If you keep using the same tag, you'll be running the same version of the pipeline, even if there have been changes to the code since.

First, go to the [Sage-Bionetworks-Workflows/nf-sra2fastq releases page](https://github.com/Sage-Bionetworks-Workflows/nf-sra2fastq/releases) and find the latest pipeline version - numeric only (eg. `1.3.1`). Then specify this when running the pipeline with `-r` (one hyphen) - eg. `-r 1.3.1`. Of course, you can switch to another version by changing the number after the `-r` flag.

This version number will be logged in reports when you run the pipeline, so that you'll know what you used when you look back in the future.

To further assist in reproducibility, you can use share and reuse [parameter files](#running-the-pipeline) to repeat pipeline runs with the same settings without having to write out a command with every single parameter.

> [!TIP]
> If you wish to share such profile (such as upload as supplementary material for academic publications), make sure to NOT include cluster specific paths to files, nor institutional specific profiles.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen (pipeline parameters use a double-hyphen)

### `-profile`

Use this parameter to choose a configuration profile. Profiles can give configuration presets for different compute environments.

Several generic profiles are bundled with the pipeline which instruct the pipeline to use software packaged using different methods (Docker, Singularity, Podman, Shifter, Charliecloud, Apptainer, Conda) - see below.

> [!IMPORTANT]
> We highly recommend the use of Docker or Singularity containers for full pipeline reproducibility, however when this is not possible, Conda is also supported.

The pipeline also dynamically loads configurations from [https://github.com/nf-core/configs](https://github.com/nf-core/configs) when it runs, making multiple config profiles for various institutional clusters available at run time. For more information and to check if your system is supported, please see the [nf-core/configs documentation](https://github.com/nf-core/configs#documentation).

Note that multiple profiles can be loaded, for example: `-profile test,docker` - the order of arguments is important!
They are loaded in sequence, so later profiles can overwrite earlier profiles.

If `-profile` is not specified, the pipeline will run locally and expect all software to be installed and available on the `PATH`. This is _not_ recommended, since it can lead to different results on different machines dependent on the computer environment.

- `test`
  - A profile with a complete configuration for automated testing
  - Includes links to test data so needs no other parameters
- `docker`
  - A generic configuration profile to be used with [Docker](https://docker.com/)
- `singularity`
  - A generic configuration profile to be used with [Singularity](https://sylabs.io/docs/)
- `podman`
  - A generic configuration profile to be used with [Podman](https://podman.io/)
- `shifter`
  - A generic configuration profile to be used with [Shifter](https://nersc.gitlab.io/development/shifter/how-to-use/)
- `charliecloud`
  - A generic configuration profile to be used with [Charliecloud](https://charliecloud.io/)
- `apptainer`
  - A generic configuration profile to be used with [Apptainer](https://apptainer.org/)
- `wave`
  - A generic configuration profile to enable [Wave](https://seqera.io/wave/) containers. Use together with one of the above (requires Nextflow `24.03.0-edge` or later).

### `-resume`

Specify this when restarting a pipeline. Nextflow will use cached results from any pipeline steps where the inputs are the same, continuing from where it got to previously. For input to be considered the same, not only the names must be identical but the files' contents as well. For more info about this parameter, see [this blog post](https://www.nextflow.io/blog/2019/demystifying-nextflow-resume.html).

You can also supply a run name to resume a specific run: `-resume [run-name]`. Use the `nextflow log` command to show previous run names.

### `-c`

Specify the path to a specific config file (this is a core Nextflow command). See the [nf-core website documentation](https://nf-co.re/usage/configuration) for more information.

## Custom configuration

### Resource requests

Whilst the default requirements set within the pipeline will hopefully work for most people and with most input data, you may find that you want to customise the compute resources that the pipeline requests. Each step in the pipeline has a default set of requirements for number of CPUs, memory and time. For most of the pipeline steps, if the job exits with any of the error codes specified [here](https://github.com/nf-core/rnaseq/blob/4c27ef5610c87db00c3c5a3eed10b1d161abf575/conf/base.config#L18) it will automatically be resubmitted with higher resources request (2 x original, then 3 x original). If it still fails after the third attempt then the pipeline execution is stopped.

To change the resource requests, please see the [max resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#set-max-resources) and [customise process resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) section of the nf-core website.

### Custom Containers

There is no `conda` profile. Every process here runs sra-tools and pigz from one pinned container and declares no conda packages, so a conda profile would leave each of them to whatever happened to be on PATH. The container is also what keeps pigz's output byte-identical between runs.

In some cases, you may wish to change the container used by a pipeline step for a particular tool. By default, nf-core pipelines use containers and software from the [biocontainers](https://biocontainers.pro/) or [bioconda](https://bioconda.github.io/) projects. However, in some cases the pipeline specified version maybe out of date.

To use a different container from the default specified in a pipeline, please see the [updating tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) section of the nf-core website.

### Custom Tool Arguments

A pipeline might not always support every possible argument or option of a particular tool used in pipeline. Fortunately, nf-core pipelines provide some freedom to users to insert additional parameters that the pipeline does not include by default.

To learn how to provide additional arguments to a particular tool of the pipeline, please see the [customising tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments) section of the nf-core website.

### nf-core/configs

In most cases, you will only need to create a custom config as a one-off but if you and others within your organisation are likely to be running nf-core pipelines regularly and need to use the same settings regularly it may be a good idea to request that your custom config file is uploaded to the `nf-core/configs` git repository. Before you do this please can you test that the config file works with your pipeline of choice using the `-c` parameter. You can then create a pull request to the `nf-core/configs` repository with the addition of your config file, associated documentation file (see examples in [`nf-core/configs/docs`](https://github.com/nf-core/configs/tree/master/docs)), and amending [`nfcore_custom.config`](https://github.com/nf-core/configs/blob/master/nfcore_custom.config) to include your custom profile.

See the main [Nextflow documentation](https://www.nextflow.io/docs/latest/config.html) for more information about creating your own configuration files.

If you have any questions or issues please send us a message on [Slack](https://nf-co.re/join/slack) on the [`#configs` channel](https://nfcore.slack.com/channels/configs).

## Running in the background

Nextflow handles job submissions and supervises the running jobs. The Nextflow process must run until the pipeline is finished.

The Nextflow `-bg` flag launches Nextflow in the background, detached from your terminal so that the workflow does not stop if you log out of your session. The logs are saved to a file.

Alternatively, you can use `screen` / `tmux` or similar tool to create a detached session which you can log back into at a later time.
Some HPC setups also allow you to run nextflow within a cluster job submitted your job scheduler (from where it submits more jobs).

## Nextflow memory requirements

In some cases, the Nextflow Java virtual machines can start to request a large amount of memory.
We recommend adding the following line to your environment to limit this (typically in `~/.bashrc` or `~./bash_profile`):

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
