// Fails the run unless it converted to one FASTQ per read in its spots, each holding
// meta.spots reads and together holding meta.bases bases. Renames the FASTQs to the names
// they are published under and writes one manifest row per FASTQ with its mean read length,
// MD5 and size.
process FASTQ_CHECK {
    tag "$meta.id"
    label 'process_single'

    container 'community.wave.seqera.io/library/sra-tools_pigz:dd7a0b6dd85ec25a'

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path('*.fastq.gz', includeInputs: true), emit: reads
    path "${meta.id}.csv", emit: manifest
    tuple val("${task.process}"), val('pigz'), eval("pigz --version 2>&1 | sed 's/pigz //'"), topic: versions, emit: versions_pigz

    script:
    def nreads = meta.nreads as int
    // fasterq-dump numbers the FASTQs only when the spot holds more than one read
    def expected = nreads == 1 ? [ "${meta.id}.fastq.gz" ] : (1..nreads).collect { n -> "${meta.id}_${n}.fastq.gz" }
    // A run given a 10x library name is published under the names 10x's tools parse
    def published = meta.published ?: expected
    """
    set -o pipefail

    expected=( ${expected.join(' ')} )
    published=( ${published.join(' ')} )
    staged=( *.fastq.gz )
    if [ \${#staged[@]} -ne \${#expected[@]} ]; then
        echo "${meta.id} converted to \${#staged[@]} FASTQs (\${staged[*]}); its spots hold ${nreads} read(s), so it should hold \${#expected[@]} (\${expected[*]})" >&2
        exit 1
    fi
    for f in "\${expected[@]}"; do
        if [ ! -e "\$f" ]; then
            echo "${meta.id} converted to \${staged[*]}, which does not include \$f" >&2
            exit 1
        fi
    done

    echo "Run,Read,Filename,ReadLength,Checksum,Size" > ${meta.id}.csv
    bases=0
    for i in \${!expected[@]}; do
        f=\${expected[\$i]}
        # Command substitution, not process substitution, so pipefail sees a pigz that
        # refuses a truncated or corrupt stream
        if ! counts=\$(pigz -dc "\$f" | awk 'NR % 4 == 2 { n++; b += length(\$0) } END { len = n ? sprintf("%.1f", b / n) : "0"; sub(/\\.0\$/, "", len); printf "%.0f %.0f %s\\n", n, b, len }'); then
            echo "\$f is not a complete gzip stream" >&2
            exit 1
        fi
        read n b len <<< "\$counts"
        if [ "\$n" != "${meta.spots}" ]; then
            echo "\$f has \$n reads; the .sra has ${meta.spots} spots" >&2
            exit 1
        fi
        bases=\$((bases + b))
        echo "${meta.id},\$((i + 1)),\${published[\$i]},\$len,\$(md5sum "\$f" | cut -d' ' -f1),\$(stat -L -c %s "\$f")" >> ${meta.id}.csv
    done
    if [ "\$bases" != "${meta.bases}" ]; then
        echo "${meta.id}'s FASTQs hold \$bases bases; the .sra has ${meta.bases}" >&2
        exit 1
    fi

    # Only a run that passed every check is renamed, so a run that failed publishes nothing
    for i in \${!expected[@]}; do
        if [ "\${expected[\$i]}" != "\${published[\$i]}" ]; then
            mv "\${expected[\$i]}" "\${published[\$i]}"
        fi
    done
    """
}
