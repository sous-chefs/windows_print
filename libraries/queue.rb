# frozen_string_literal: true

module WindowsPrintCookbook
  module Helpers
    def job_guard(policy, timeout, printer: nil, port: nil)
      return '' if policy == :preserve

      if policy == :cancel && printer.to_s.strip.empty?
        raise ArgumentError, 'Cancellation requires a named printer'
      end

      selection = if port
                    "Get-Printer -ErrorAction Stop | Where-Object { ($_.PortName -split ',') -contains #{ps_literal(port)} }"
                  else
                    print_selection(:printer, printer)
                  end
      # Check all queues sharing a port before cancelling anything.
      check = if policy == :cancel
                "if ($jobs.Count -gt 0 -and $queue.Name -ne #{ps_literal(printer)}) { throw 'Another printer using this port has queued jobs' }"
              end
      handle = case policy
               when :cancel
                 'foreach ($job in $pending) { Remove-PrintJob -InputObject $job -ErrorAction Stop }; break'
               when :wait
                 "if ([DateTime]::UtcNow -ge $deadline) { throw 'Timed out waiting for print jobs' }; Start-Sleep -Seconds 1"
               else
                 "throw 'Printer has queued jobs'"
               end
      <<~POWERSHELL
        $ErrorActionPreference = 'Stop'
        $deadline = [DateTime]::UtcNow.AddSeconds(#{Integer(timeout)})
        while ($true) {
          $pending = @()
          foreach ($queue in @(#{selection})) {
            $jobs = @(Get-PrintJob -PrinterObject $queue -ErrorAction Stop)
            #{check}
            $pending += $jobs
          }
          if ($pending.Count -eq 0) { break }
          #{handle}
        }
      POWERSHELL
    end
  end
end
