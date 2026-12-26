# windows_print_port

Address updates use Windows Script Host, which cannot preserve embedded double
quotes in port-name arguments and consumes names beginning with `//` as host
options. Such updates fail before mutation. Port creation and deletion do not use
Script Host and retain literal-name handling.

Creates, updates or deletes one standard TCP/IP printer port.
Actions: `:create` (default), `:delete`.

| Property | Default | Purpose |
| --- | --- | --- |
| `port_name` | resource name | Exact port name |
| `ipv4_address` | unset | Required for create; the printer's IPv4 address |

```ruby
windows_print_port 'Office TCP' do
  ipv4_address '192.0.2.10'
end
```

An address change updates the existing port through Microsoft's `prnport.vbs`,
retaining printer queues and other port settings. Windows' printing administration
scripts must be installed. The resource rejects an existing non-TCP/IP port with
the same name. Delete does not require an address and Windows rejects removal of
a port still in use by a queue.

## Queued jobs

The `job_policy` property applies only when updating existing port addresses. Creation, deletion and unchanged settings do not run job handling.

* `:preserve` (default) leaves jobs alone and lets Windows decide whether the update can proceed.
* `:fail` stops before the update if jobs are present.
* `:wait` polls once per second until the queues drain. Set `job_timeout` to 1–3000 seconds (default 60) per update.
* `:cancel` permanently removes queued jobs for the exact queue specified by the required **job_printer** property. Jobs on another printer sharing the port block the address update before cancellation.

Job queries and cancellation errors stop the update. New jobs can still arrive between the check and the Windows operation. Schedule disruptive changes during a maintenance window.
