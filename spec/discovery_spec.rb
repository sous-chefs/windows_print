# frozen_string_literal: true

require 'spec_helper'
require_relative '../libraries/discovery'
require 'tmpdir'

describe 'printer driver discovery' do
  subject(:helper) { Object.new.extend(WindowsPrintCookbook::Helpers) }

  let(:package) do
    <<~INF
      [Version]
      Class=Printer
      [Manufacturer]
      Vendor = Drivers,NTamd64,NTx86
      [Drivers.NTamd64]
      %model% = Install,Hardware
      [Drivers.NTx86]
      "Legacy Printer" = Install32
      [Strings]
      Model = "Office O'Brien"
    INF
  end

  around do |example|
    Dir.mktmpdir do |folder|
      @root = folder
      example.run
    end
  end

  it 'finds mixed-case INF files and resolves model string references' do
    path = File.join(@root, 'vendor.INF')
    File.write(path, package)
    expect(helper.discover_driver(@root, nil, 'x64')).to eq([path, "Office O'Brien"])
    expect(helper.discover_driver(@root, nil, 'x86')).to eq([path, 'Legacy Printer'])
  end

  it 'reads UTF-16 vendor media and scans nested folders only when enabled' do
    Dir.mkdir(File.join(@root, 'media'))
    path = File.join(@root, 'media', 'vendor.inf')
    File.binwrite(path, "\uFEFF#{package}".encode('UTF-16LE'))
    expect { helper.discover_driver(@root, nil, 'x64') }.to raise_error(ArgumentError, /no matching/i)
    expect(helper.discover_driver(@root, nil, 'x64', recursive: true)).to eq([path, "Office O'Brien"])
  end

  it 'requires one file and one model and allows either selector to narrow matches' do
    first = File.join(@root, 'first.inf')
    File.write(first, package)
    File.write(File.join(@root, 'other.inf'), package.gsub("Office O'Brien", 'Office Two'))
    expect { helper.discover_driver(@root, nil, 'x64') }.to raise_error(ArgumentError, /Multiple/)
    expect(helper.discover_driver(@root, nil, 'x64', name: "office o'brien")).to eq([first, "Office O'Brien"])
    expect(helper.discover_driver(@root, 'first.inf', 'x64')).to eq([first, "Office O'Brien"])
  end

  it 'rejects missing model strings' do
    File.write(File.join(@root, 'missing.inf'), package.sub('%model%', '%unknown%'))
    expect { helper.discover_driver(@root, nil, 'x64') }.to raise_error(ArgumentError, /unresolved/i)
  end
end

describe 'printer with driver discovery' do
  step_into :windows_print_printer
  platform 'windows', '2019'

  before do
    allow_any_instance_of(WindowsPrintCookbook::Helpers).to receive(:discover_driver).and_return(['C:/drivers/sub/first.inf', 'Office'])
    allow_any_instance_of(Chef::Provider).to receive(:powershell_out!).and_return(double(stdout: 'null'))
  end

  recipe do
    windows_print_printer 'Queue' do
      inf_path 'C:/drivers'
      discover_driver true
      recursive_search true
      port_name 'FILE:'
    end
  end

  it 'uses the discovered file for staging and the model for queue creation' do
    expect(chef_run).to install_windows_print_driver('Office').with(inf_path: 'C:/drivers/sub', inf_file: 'first.inf')
    expect(chef_run.powershell_script('Configure printer Queue').code).to include("-DriverName 'Office'")
  end
end
