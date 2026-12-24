import rmetrics

function main() {
    let descs = rmetrics.all()
    print("descs={descs.length()}\n")
    let mutable samples: [GoMetricsSample] = []
    let mutable i = 0
    while i < descs.length() {
        samples.push(GoMetricsSample(name: descs[i].name, value: rmetrics.bad_value()))
        i += 1
    }
    rmetrics.read(samples)
    let mutable hist_count = 0
    i = 0
    while i < samples.length() {
        let v = samples[i].value
        let k = rmetrics.value_kind(v)
        if k == rmetrics.KIND_UINT64 then {
            print("u {samples[i].name}={rmetrics.value_uint64(v) >= 0}\n")
        } else if k == rmetrics.KIND_FLOAT64 then {
            print("f {samples[i].name}={rmetrics.value_float64(v)}\n")
        } else if k == rmetrics.KIND_FLOAT64_HISTOGRAM then {
            let h = rmetrics.value_float64_histogram(v)
            let counts = rmetrics.histogram_counts(h)
            let buckets = rmetrics.histogram_buckets(h)
            hist_count += 1
            print("h {rmetrics.sample_name(samples[i])} counts={counts.length()} buckets={buckets.length()}\n")
        } else {
            print("bad {samples[i].name}\n")
        }
        i += 1
    }
    print("hist={hist_count}\n")
    let unknown = [GoMetricsSample(name: "/no/such/metric:bytes", value: rmetrics.uint_value(7))]
    rmetrics.read(unknown)
    print("unknown kind={rmetrics.value_kind(unknown[0].value)} bad={rmetrics.value_kind(unknown[0].value) == rmetrics.KIND_BAD}\n")
    let d = descs[0]
    print("desc name_ok={rmetrics.description_name(d).length() > 0} desc_ok={rmetrics.description_description(d).length() > 0} kind={rmetrics.description_kind(d)} cumulative={rmetrics.description_cumulative(d)}\n")
    print("go_rmetrics_test ok\n")
}
