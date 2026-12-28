# Flutter'in her derlemede yeniden olusturdugu Xcode projesine widget eklentisini ekler.
require 'xcodeproj'
require 'fileutils'

ios = File.expand_path(ARGV[0])
here = __dir__
name = 'GlucoseWidget'
project = Xcodeproj::Project.open(File.join(ios, 'Runner.xcodeproj'))
exit 0 if project.targets.any? { |t| t.name == name }

runner = project.targets.find { |t| t.name == 'Runner' } or abort 'HATA: Runner hedefi yok'
release = runner.build_configurations.find { |c| c.name == 'Release' }
bundle = release.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] or abort 'HATA: bundle id yok'

dir = File.join(ios, name)
FileUtils.mkdir_p(dir)
FileUtils.cp(File.join(here, 'GlucoseWidget.swift'), dir)
FileUtils.cp(File.join(here, 'Info.plist'), dir)
FileUtils.cp(File.join(here, '..', 'ios', 'Classes', 'GlucoseAttributes.swift'), dir)

target = project.new_target(:app_extension, name, :ios, '16.1')
group = project.main_group.new_group(name, name)
refs = ['GlucoseWidget.swift', 'GlucoseAttributes.swift'].map { |f| group.new_file(f) }
target.add_file_references(refs)
target.add_build_configuration('Profile', :release) unless target.build_configurations.any? { |c| c.name == 'Profile' }
target.build_configurations.each do |c|
  c.build_settings.merge!(
    'PRODUCT_NAME' => name,
    'PRODUCT_BUNDLE_IDENTIFIER' => "#{bundle}.widget",
    'INFOPLIST_FILE' => "#{name}/Info.plist",
    'IPHONEOS_DEPLOYMENT_TARGET' => '16.1',
    'SDKROOT' => 'iphoneos',
    'SWIFT_VERSION' => '5.0',
    'TARGETED_DEVICE_FAMILY' => '1',
    'SKIP_INSTALL' => 'YES',
    'CODE_SIGNING_ALLOWED' => 'NO',
    'APPLICATION_EXTENSION_API_ONLY' => 'YES',
    'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks'
  )
end

runner.add_dependency(target)
embed = runner.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
file = embed.add_file_reference(target.product_reference)
file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# "Thin Binary" adimindan once olmazsa Xcode "Cycle inside Runner" hatasi verir.
thin = runner.build_phases.find { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
runner.build_phases.move(embed, runner.build_phases.index(thin)) if thin

project.save
puts "Widget eklentisi eklendi: #{bundle}.widget"
