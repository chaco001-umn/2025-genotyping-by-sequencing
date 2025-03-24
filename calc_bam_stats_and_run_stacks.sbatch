#!/bin/bash
#SBATCH -N 1
#SBATCH --time=08:00:00
#SBATCH --ntasks=8
#SBATCH --mem=50g
#SBATCH --account=remucald
#SBATCH --mail-type=BEGIN,END

set -e
SAMDIR=/home/remucald/shared/software/samtools1.21/bin/samtools
STACKS=/home/remucald/shared/software/stacks2.68

OUTPUT_DIR=$1 # this is the top output dir for the project
POP_MAP=$2 # the full path to the population map txt mapping fastq prefixes to populations
BAM_DIR=${OUTPUT_DIR}/bams
STACKS_DIR=${OUTPUT_DIR}/stacks
RESULTS_DIR=${OUTPUT_DIR}/results


# check if the DONE file exists and exit if so
if [ -f $STACKS_DIR/stacks.DONE ]; then
    echo "STACKS already completed, skipping ahead..."
    exit 0
fi

# if the previous one ran but didn't complete (ie there is a directory there), then remove it
if [ -d $STACKS_DIR ]; then
    rm -R $STACKS_DIR
fi

mkdir -p $STACKS_DIR
mkdir -p $RESULTS_DIR


# calculate flagstats
echo "calculating sam flagstats and putting results into ${RESULTS_DIR}/mapping_rates.txt..."
if [ -f "${RESULTS_DIR}/mapping_rates.txt" ]; then
    rm "${RESULTS_DIR}/mapping_rates.txt"
fi
cd ${BAM_DIR}
for filename in *.bam ; do 
    echo $filename >> ${RESULTS_DIR}/mapping_rates.txt
    ${SAMDIR} flagstat $filename >> ${RESULTS_DIR}/mapping_rates.txt 
    echo "\n" >> ${RESULTS_DIR}/mapping_rates.txt 
done
echo "done calculating flagstats. Continuing to STACKS analysis..."

# run stacks


# location of bam files
cd $BAM_DIR

echo "running gstacks..."
# run gstacks once
${STACKS}/gstacks -I $BAM_DIR \
    -M $POP_MAP \
    -O $STACKS_DIR -t 8

echo "running stacks/populations..."
mkdir -p $STACKS_DIR/pca
# run populations to create output for PCA/SNPRelate
${STACKS}/populations -P $STACKS_DIR \
    -M $POP_MAP \
    -O $STACKS_DIR/pca -t 8 \
    --ordered-export --fstats --write-single-snp --vcf

echo "running stacks/populations in radpainter mode..."
mkdir -p $STACKS_DIR/radpainter
# run populations to create output for radpainter
${STACKS}/populations -P $STACKS_DIR \
    -M $POP_MAP \
    -O $STACKS_DIR/radpainter \
    -t 8 --ordered-export --fstats --radpainter --vcf
    
echo "stacks step complete! touching done file: $STACKS_DIR/stacks.DONE"
touch "$STACKS_DIR/stacks.DONE"