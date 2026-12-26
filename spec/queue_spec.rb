# frozen_string_literal: true

require 'spec_helper'
require_relative '../libraries/queue'
require_relative '../libraries/helpers'

describe 'job handling' do
  subject(:helper) { Object.new.extend(WindowsPrintCookbook::Helpers) }

  it 'does not touch jobs by default' do
    expect(helper.job_guard(:preserve, 60, printer: 'Office')).to eq('')
  end

  it 'checks every exact pooled port reference and waits without cancelling' do
    code = helper.job_guard(:wait, 90, port: "Office's Port")
    expect(code).to include("-contains 'Office''s Port'", 'Get-PrintJob -PrinterObject', 'AddSeconds(90)', 'Start-Sleep')
    expect(code).not_to include('Remove-PrintJob')
  end

  it 'requires a single named queue for cancellation' do
    expect { helper.job_guard(:cancel, 10, port: 'Office') }.to raise_error(ArgumentError, /named printer/)
    code = helper.job_guard(:cancel, 10, port: 'Office', printer: 'Queue [1]')
    expect(code).to include("$queue.Name -ne 'Queue [1]'", 'Remove-PrintJob -InputObject $job')
  end
end

describe 'queue updates' do
  step_into :windows_print_printer
  platform 'windows', '2019'
  let(:location) { 'Old' }

  before do
    state = { 'DriverName' => 'Generic', 'PortName' => 'TCP', 'Location' => location, 'Shared' => false }
    allow_any_instance_of(Chef::Provider).to receive(:powershell_out!).and_return(double(stdout: state.to_json))
  end

  recipe do
    windows_print_printer 'Queue' do
      driver_name 'Generic'
      port_name 'TCP'
      ipv4_address '192.0.2.10'
      location 'New'
      job_policy :cancel
    end
  end

  it 'scopes port and printer cancellations to the managed queue' do
    expect(chef_run).to create_windows_print_port('TCP').with(job_policy: :cancel, job_printer: 'Queue')
    code = chef_run.powershell_script('Configure printer Queue').code
    expect(code.index('Remove-PrintJob')).to be < code.index('Set-Printer')
    expect(code).to include("$_.Name -eq 'Queue'")
  end

  context 'matching state' do
    let(:location) { 'New' }

    it 'does not cancel queued jobs on a no-op' do
      expect(chef_run).not_to run_powershell_script('Configure printer Queue')
    end
  end
end

describe 'TCP port updates' do
  step_into :windows_print_port
  platform 'windows', '2019'

  before do
    allow_any_instance_of(Chef::Provider).to receive(:powershell_out!).and_return(double(stdout: '{"PrinterHostAddress":"192.0.2.9"}'))
    allow_any_instance_of(WindowsPrintCookbook::Helpers).to receive(:printer_admin_script).and_return('C:/scripts/prnport.vbs')
  end

  recipe do
    windows_print_port 'TCP' do
      ipv4_address '192.0.2.10'
      job_policy :fail
    end
  end

  it 'checks for queued jobs before changing the address' do
    code = chef_run.powershell_script('Configure printer port TCP').code
    expect(code.index('Get-PrintJob')).to be < code.index('Start-Process')
    expect(code).not_to include('Remove-PrintJob')
  end
end
