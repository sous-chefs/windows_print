# windows_print_printer

Creates or reconciles a local print queue. Actions: `:create` (default), `:delete`.

| Property | Default | Purpose |
| --- | --- | --- |
| `printer_name` | resource name | Exact queue name |
| `driver_name` | unset | Required for create unless discovery selects a single model |
| `discover_driver` | `false` | Select a printer model and INF from the trusted `inf_path` directory |
| `recursive_search` | `false` | Include subdirectories during discovery |
| `ports` | `{}` | Port-name to IPv4-address mapping; use `nil` to reference an existing port |
| `port_name`, `ipv4_address` | unset | Alternative single-port form; do not combine with `ports` |
| `share_name` | `''` | Empty means unshared |
| `location`, `comment` | `''` | Queue metadata; empty clears the field |
| `inf_path`, `inf_file`, `environment`, `version` | driver defaults | Passed to `windows_print_driver` |

```ruby
windows_print_printer 'Office' do
  driver_name 'Generic / Text Only'
  ports 'Office TCP' => '192.0.2.10'
  share_name 'Office'
  location 'First floor'
end
```

The resource creates the requested ports and driver before configuring the queue.
It updates existing queue properties and does nothing when they already match.
Comma-separated port names are reserved for Windows printer pooling and cannot
be used as an individual port name.

Delete requires only the queue name. Shared drivers and ports remain installed;
remove them with their own resources after deleting all queues that use them.

Driver packages on network shares must be accessible to the Chef/Cinc execution
account. The resource does not accept separate network credentials.

## Vendor driver discovery

```ruby
windows_print_printer 'Office' do
  port_name 'Office TCP'
  inf_path 'C:/drivers/office'
  discover_driver true
  recursive_search true
end
```

Use a trusted directory containing a single matching printer package. Discovery reads UTF-8 or BOM-marked UTF-16 INF files on every converge. It checks `Class=Printer`, follows [Manufacturer](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/inf-manufacturer-section) references for the selected architecture, and resolves literal [model names](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/inf-models-section) or references to the base `[Strings]` section.

Set `driver_name` or `inf_file` to narrow matches by exact name, ignoring case. Missing and ambiguous results stop before ports or drivers change. Discovery does not rank OS versions or interpret localised sections, multiline entries or complex quoted fields. Use the explicit model and file with discovery disabled for those packages.

## Queued jobs

The `job_policy` property applies only when updating existing queues or changing their managed port addresses. Creation, deletion and unchanged settings do not run job handling.

* `:preserve` (default) leaves jobs alone and lets Windows decide whether the update can proceed.
* `:fail` stops before the update if jobs are present.
* `:wait` polls once per second until the queues drain. Set `job_timeout` to 1–3000 seconds (default 60) per update.
* `:cancel` permanently removes queued jobs for this printer. Jobs on another printer sharing the port block the address update before cancellation.

Job queries and cancellation errors stop the update. New jobs can still arrive between the check and the Windows operation. Schedule disruptive changes during a maintenance window.
