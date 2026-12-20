# A page past the end (a stale link, books removed meanwhile) raises Pagy::RangeError instead of
# rendering an empty list; ApplicationController sends it to the last page.
Pagy::OPTIONS[:raise_range_error] = true
