# ADR 16: Crash reports use MetricKit and stay local

No third-party crash SDK (the dependency list is fixed). MetricKit delivers the previous run's crash and
hang diagnostics at the next launch; Bareto writes them to `~/Library/Logs/Bareto/` and uploads nothing.
