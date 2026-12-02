//
// Subworkflow with functionality specific to the Sage-Bionetworks-Workflows/nf-sra2fastq pipeline
//

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT FUNCTIONS / MODULES / SUBWORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { UTILS_NFSCHEMA_PLUGIN     } from '../../nf-core/utils_nfschema_plugin'
include { paramsSummaryMap          } from 'plugin/nf-schema'
include { samplesheetToList         } from 'plugin/nf-schema'
include { paramsHelp                } from 'plugin/nf-schema'
include { completionEmail           } from '../../nf-core/utils_nfcore_pipeline'
include { completionSummary         } from '../../nf-core/utils_nfcore_pipeline'
include { UTILS_NFCORE_PIPELINE     } from '../../nf-core/utils_nfcore_pipeline'
include { UTILS_NEXTFLOW_PIPELINE   } from '../../nf-core/utils_nextflow_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    SUBWORKFLOW TO INITIALISE PIPELINE
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PIPELINE_INITIALISATION {

    take:
    version           // boolean: Display version and exit
    validate_params   // boolean: Boolean whether to validate parameters against the schema at runtime
    monochrome_logs   // boolean: Do not use coloured log outputs
    nextflow_cli_args //   array: List of positional nextflow CLI args
    outdir            //  string: The output directory where the results will be saved
    input             //  string: Path to input samplesheet
    help              // boolean: Display help message and exit
    help_full         // boolean: Show the full help message
    show_hidden       // boolean: Show hidden parameters in the help message

    main:

    ch_versions = channel.empty()

    //
    // Print version and exit if required and dump pipeline parameters to JSON file
    //
    UTILS_NEXTFLOW_PIPELINE (
        version,
        true,
        outdir,
        false                    // no conda or mamba profile: nothing to warn about
    )

    //
    // Validate parameters and generate parameter summary to stdout
    //

    def before_text = ""
    def after_text = ""
    if (monochrome_logs) {
        before_text = before_text.replaceAll(/\033\[[0-9;]*m/, '')
    }

    command = "nextflow run ${workflow.manifest.name} -profile <docker/singularity/.../institute> --input samplesheet.csv --outdir <OUTDIR>"

    UTILS_NFSCHEMA_PLUGIN (
        workflow,
        validate_params,
        null,
        help,
        help_full,
        show_hidden,
        before_text,
        after_text,
        command,
        null
    )

    //
    // Check config provided to the pipeline
    //
    UTILS_NFCORE_PIPELINE (
        nextflow_cli_args
    )

    //
    // Create channel from input file provided through params.input
    //

    channel
        .fromList(samplesheetToList(input, "${projectDir}/assets/schema_input.json"))
        .map { meta, sra -> [ meta.id, meta + [ single_end: false ], sra ] }
        .groupTuple()
        .map { samplesheet ->
            validateInputSamplesheet(samplesheet)
        }
        .set { ch_samplesheet }

    emit:
    samplesheet = ch_samplesheet
    versions    = ch_versions
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    SUBWORKFLOW FOR PIPELINE COMPLETION
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PIPELINE_COMPLETION {

    take:
    email           //  string: email address
    email_on_fail   //  string: email address sent on pipeline failure
    plaintext_email // boolean: Send plain-text email instead of HTML
    outdir          //    path: Path to output directory where results will be published
    monochrome_logs // boolean: Disable ANSI colour codes in log output

    main:
    summary_params = paramsSummaryMap(workflow, parameters_schema: "nextflow_schema.json")

    //
    // Completion email and summary
    //
    workflow.onComplete {
        if (email || email_on_fail) {
            completionEmail(
                summary_params,
                email,
                email_on_fail,
                plaintext_email,
                outdir,
                monochrome_logs,
                []
            )
        }

        completionSummary(monochrome_logs)

    }

    workflow.onError {
        log.error "Pipeline failed. Please refer to troubleshooting docs for common issues: https://nf-co.re/docs/running/troubleshooting"
    }
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// Validate channels from input samplesheet
//
//
// The read labels 10x's tools expect, worked out from the length and type of each read in
// the spot. Returns null when the run's layout is not one of the shapes below, so that a
// caller can stop rather than publish a mislabelled barcode read.
//
// 10x stores a 3' GEX run as the cDNA read, a barcode-and-UMI read and one or two index reads,
// and a Multiome ATAC run as two genomic reads around the barcode and index reads. The
// biological reads carry the sequence, so READ_TYPE separates them from the barcode and index
// reads, and among the technical reads length tells a barcode (16-32 bp) from an index
// (6-12 bp). The index reads are labelled I1 and I2 in the order the spot stores them.
//
// A run whose barcode read was sequenced to full length is typed biological, because it holds
// sequence past the UMI. Its spot is two biological reads and an index, which length cannot
// tell apart: such a run needs the samplesheet's `reads` column.
//
def tenxReadLabels(lens, types) {
    def bio = (0..<types.size()).findAll { i -> types[i] == 'B' }
    def tech = (0..<types.size()).findAll { i -> types[i] == 'T' }
    // Among the technical reads, length tells a barcode read from an index read
    def barcodes = tech.findAll { i -> lens[i] >= 16 && lens[i] <= 32 }
    def indexes = tech.findAll { i -> lens[i] >= 6 && lens[i] <= 12 }
    def resolved = barcodes.size() == 1 && indexes.size() == 1 && barcodes[0] != indexes[0]
    def labels = types.collect { null }

    if (bio.size() == 1 && tech.size() == 2) {
        // 3' GEX, single index: the cDNA read, plus a barcode-and-UMI read and an index read
        if (!resolved) {
            return null
        }
        labels[bio[0]] = 'R2'
        labels[barcodes[0]] = 'R1'
        labels[indexes[0]] = 'I1'
    }
    else if (bio.size() == 1 && tech.size() == 3) {
        // 3' GEX, dual index: the same, with a second index read
        if (barcodes.size() != 1 || indexes.size() != 2 || indexes.contains(barcodes[0])) {
            return null
        }
        labels[bio[0]] = 'R2'
        labels[barcodes[0]] = 'R1'
        labels[indexes[0]] = 'I1'
        labels[indexes[1]] = 'I2'
    }
    else if (bio.size() == 2 && tech.size() == 2) {
        // Multiome ATAC: two genomic reads, a barcode read and an index read
        if (!resolved) {
            return null
        }
        labels[bio[0]] = 'R1'
        labels[bio[1]] = 'R3'
        labels[barcodes[0]] = 'R2'
        labels[indexes[0]] = 'I1'
    }
    else if (bio.size() == 2 && tech.size() == 0) {
        labels[bio[0]] = 'R1'
        labels[bio[1]] = 'R2'
    }
    else {
        return null
    }
    return labels
}

//
// The 10x filename for read `label` of a library, as Cell Ranger and Cell Ranger ARC parse
// it: the library name, the sample number, the lane and the read.
//
def tenxFilename(library, lane, label) {
    def lane_number = (lane as int).toString().padLeft(3, '0')
    return "${library}_S1_L${lane_number}_${label}_001.fastq.gz"
}

def validateInputSamplesheet(input) {
    def (metas, sras) = input[1..2]

    // Each sample is one run, so it names one .sra file
    if (sras.size() != 1) {
        error("Please check input samplesheet -> Sample ${metas[0].id} appears ${sras.size()} times; each run must have one row")
    }

    return [ metas[0], sras[0] ]
}
//
// Generate methods description for MultiQC
//
def toolCitationText() {
    def citation_text = [
            "Tools used in the workflow included:",
            "SRA Toolkit (NCBI),",
            "pigz (Adler)."
        ].join(' ').trim()

    return citation_text
}

def toolBibliographyText() {
    def reference_text = [
        "<li>NCBI SRA Toolkit. https://github.com/ncbi/sra-tools</li>",
        "<li>Adler M. pigz: a parallel implementation of gzip. https://zlib.net/pigz/</li>"
        ].join(' ').trim()

    return reference_text
}

def methodsDescriptionText(mqc_methods_yaml) {
    // Convert  to a named map so can be used as with familiar NXF ${workflow} variable syntax in the MultiQC YML file
    def meta = [:]
    meta.workflow = workflow.toMap()
    meta["manifest_map"] = workflow.manifest.toMap()

    // Pipeline DOI
    if (meta.manifest_map.doi) {
        // Using a loop to handle multiple DOIs
        // Removing `https://doi.org/` to handle pipelines using DOIs vs DOI resolvers
        // Removing ` ` since the manifest.doi is a string and not a proper list
        def temp_doi_ref = ""
        def manifest_doi = meta.manifest_map.doi.tokenize(",")
        manifest_doi.each { doi_ref ->
            temp_doi_ref += "(doi: <a href=\'https://doi.org/${doi_ref.replace("https://doi.org/", "").replace(" ", "")}\'>${doi_ref.replace("https://doi.org/", "").replace(" ", "")}</a>), "
        }
        meta["doi_text"] = temp_doi_ref.substring(0, temp_doi_ref.length() - 2)
    } else meta["doi_text"] = ""
    meta["nodoi_text"] = meta.manifest_map.doi ? "" : "<li>If available, make sure to update the text to include the Zenodo DOI of version of the pipeline used. </li>"

    // Tool references
    meta["tool_citations"] = ""
    meta["tool_bibliography"] = ""

    meta["tool_citations"] = toolCitationText().replaceAll(", \\.", ".").replaceAll("\\. \\.", ".").replaceAll(", \\.", ".")
    meta["tool_bibliography"] = toolBibliographyText()


    def methods_text = mqc_methods_yaml.text

    def engine =  new groovy.text.SimpleTemplateEngine()
    def description_html = engine.createTemplate(methods_text).make(meta)

    return description_html.toString()
}
