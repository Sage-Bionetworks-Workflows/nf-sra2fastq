/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_sra2fastq_pipeline'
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
        .map { meta, sra, spots, bases, nreads ->
            [ meta + [ spots: spots, bases: bases, nreads: nreads, single_end: nreads.toInteger() == 1 ], sra ]
        }
    SRATOOLS_FASTERQDUMP ( ch_counted, ncbi_settings, [] )
    FASTQ_CHECK ( SRATOOLS_FASTERQDUMP.out.reads )
    FASTQ_CHECK.out.manifest
        .collectFile(name: 'fastq.csv', keepHeader: true, skip: 1, sort: true, storeDir: "${outdir}/manifest")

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

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
