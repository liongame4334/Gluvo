Pod::Spec.new do |s|
  s.name             = 'liveactivity'
  s.version          = '0.0.1'
  s.summary          = 'Kilit ekrani canli etkinligi'
  s.homepage         = 'https://github.com/liongame4334/Juggluco-for-ios'
  s.license          = { :type => 'GPL-3.0' }
  s.author           = 'Juggluco4iOS'
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.weak_frameworks  = 'ActivityKit'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.5'
  s.swift_version    = '5.0'
end
