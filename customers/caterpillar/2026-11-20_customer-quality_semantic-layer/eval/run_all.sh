#!/bin/bash
cd /Users/hmassa/cat_customer_quality_demo/eval
while IFS=$'\t' read -r id q; do
  for ag in before after; do
    f=runs/${ag}_$(printf %02d $id).raw.json
    if [ -s $f ] && ! grep -q "Could not connect" $f; then continue; fi
    bash run_one.sh $ag $id "$q"
  done
done < /tmp/qs.tsv
echo ALL_DONE
