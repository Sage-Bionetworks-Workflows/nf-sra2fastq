// Fails the run unless its FASTQs are numbered 1 to N with no gaps, each holds meta.spots
// reads, and together they hold meta.bases bases. Writes one manifest row per FASTQ with
// its mean read length, MD5 and size.
process FASTQ_CHECK {
    tag "$meta.id"
    label 'process_single'

    container 'community.wave.seqera.io/library/sra-tools_pigz:dd7a0b6dd85ec25a'

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path(reads, includeInputs: true), emit: reads
    path "${meta.id}.csv", emit: manifest
    tuple val("${task.process}"), val('pigz'), eval("pigz --version 2>&1 | sed 's/pigz //'"), topic: versions, emit: versions_pigz

    script:
    """
    echo "Run,Read,Filename,ReadLength,Checksum,Size" > ${meta.id}.csv
    bases=0
    read=1
    while [ -e "${meta.id}_\$read.fastq.gz" ]; do
        f=${meta.id}_\$read.fastq.gz
        read n b len < <(pigz -dc "\$f" | awk 'NR % 4 == 2 { n++; b += length(\$0) } END { len = n ? sprintf("%.1f", b / n) : "0"; sub(/\\.0\$/, "", len); printf "%.0f %.0f %s\\n", n, b, len }')
        if [ "\$n" != "${meta.spots}" ]; then
            echo "\$f has \$n reads; the .sra has ${meta.spots} spots" >&2
            exit 1
        fi
        bases=\$((bases + b))
        echo "${meta.id},\$read,\$f,\$len,\$(md5sum "\$f" | cut -d' ' -f1),\$(stat -L -c %s "\$f")" >> ${meta.id}.csv
        read=\$((read + 1))
    done
    staged=( *.fastq.gz )
    if [ \$((read - 1)) -ne \${#staged[@]} ]; then
        echo "${meta.id} has \${#staged[@]} FASTQs, of which \$((read - 1)) run in sequence from _1" >&2
        exit 1
    fi
    if [ "\$bases" != "${meta.bases}" ]; then
        echo "${meta.id}'s FASTQs hold \$bases bases; the .sra has ${meta.bases}" >&2
        exit 1
    fi
    """
}
