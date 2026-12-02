/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_sra2fastq_pipeline'
include { tenxReadLabels         } from '../subworkflows/local/utils_nfcore_sra2fastq_pipeline'
include { tenxFilename           } from '../subworkflows/local/utils_nfcore_sra2fastq_pipeline'
include { VDB_VALIDATE           } from '../modules/local/vdb_validate'
include { SRA_STAT               } from '../modules/local/sra_stat'
include { SRATOOLS_FASTERQDUMP   } from '../modules/nf-core/sratools/fasterqdump/main'
include { FASTQ_CHECK            } from '../modules/local/fastq_check'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow SRA2FASTQ {

    take:
    ch_samplesheet // channel: samplesheet read in from --input
    outdir

    main:

    def ch_versions = channel.empty()
    def ncbi_settings = file("${projectDir}/assets/ncbi_user_settings.mkfg", checkIfExists: true)

    //
    // Validate each .sra, read its spot and base counts, convert it, and check the FASTQs
    // against those counts
    //
    VDB_VALIDATE ( ch_samplesheet, ncbi_settings )
    SRA_STAT ( VDB_VALIDATE.out.sra, ncbi_settings )
    def ch_counted = SRA_STAT.out.counts
        .map { meta, sra, spots, bases, read_lens, read_types ->
            def lens = read_lens.tokenize(',').collect { len -> len as int }
            def types = read_types.tokenize(',')
            def counted = meta + [ spots: spots, bases: bases, nreads: lens.size(), single_end: lens.size() == 1 ]
            [ counted + tenxNaming(meta, lens, types), sra ]
        }
    SRATOOLS_FASTERQDUMP ( ch_counted, ncbi_settings, [] )
    FASTQ_CHECK ( SRATOOLS_FASTERQDUMP.out.reads )
    // Sorted by file name, which is the run accession: `sort: true` would order these by their
    // work-directory paths, so the rows came out in a different order from run to run.
    FASTQ_CHECK.out.manifest
        .collectFile(name: 'fastq.csv', keepHeader: true, skip: 1, sort: { it.name }, storeDir: "${outdir}/manifest")

    //
    // Collate and save software versions
    //
    def topic_versions = channel.topic("versions")
        .distinct()
        .branch { entry ->
            versions_file: entry instanceof Path
            versions_tuple: true
        }

    def topic_versions_string = topic_versions.versions_tuple
        .map { process, tool, version ->
            [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
        }
        .groupTuple(by:0)
        .map { process, tool_versions ->
            tool_versions.unique().sort()
            "${process}:\n${tool_versions.join('\n')}"
        }

    def ch_collated_versions = softwareVersionsToYAML(ch_versions.mix(topic_versions.versions_file))
        .mix(topic_versions_string)
        .collectFile(
            storeDir: "${outdir}/pipeline_info",
            name:  'sra2fastq_software_'  + 'versions.yml',
            sort: true,
            newLine: true
        )
    emit:
    versions       = ch_versions                 // channel: [ path(versions.yml) ]
}

//
// The names a run's FASTQs are published under. A run without a library name keeps the read
// numbers fasterq-dump gives it, and adds nothing to meta. A run with one is published under
// 10x's convention, which needs each read's identity: the samplesheet's `reads` column states
// it, and otherwise it follows from the run's read layout. A layout that does not resolve
// stops the pipeline, because a mislabelled barcode read reads as a valid Cell Ranger input.
//
def tenxNaming(meta, lens, types) {
    if (!meta.library) {
        return [:]
    }
    def allowed = [ 'R1', 'R2', 'R3', 'I1', 'I2' ]
    def labels = meta.reads ? meta.reads.tokenize(',')*.trim() : tenxReadLabels(lens, types)
    if (!labels) {
        error("Sample ${meta.id} is a 10x library, but its reads cannot be told apart: the spot holds ${lens.size()} reads of ${lens.join(', ')} bp, typed ${types.join(', ')}. Name them in the samplesheet's reads column, in the order the .sra stores them.")
    }
    if (labels.size() != lens.size() || !allowed.containsAll(labels) || labels.toSet().size() != labels.size()) {
        error("Sample ${meta.id} has reads '${labels.join(',')}', which is not ${lens.size()} distinct labels out of ${allowed.join(', ')}.")
    }
    return [ read_labels: labels, published: labels.collect { label -> tenxFilename(meta.library, meta.lane, label) } ]
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
