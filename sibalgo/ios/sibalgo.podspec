Pod::Spec.new do |s|
  s.name             = 'sibalgo'
  s.version          = '0.1.0'
  s.summary          = 'Sibionics algorithm'
  s.homepage         = 'https://github.com/ctqvva/JugglucoNG'
  s.license          = { :type => 'GPL-3.0' }
  s.author           = 'JugglucoNG'
  s.source           = { :path => '.' }
  s.platform         = :ios, '15.5'
  s.dependency 'Flutter'
  # build.sh tarafindan GitHub derlemesi sirasinda uretilir.
  s.vendored_frameworks = 'SibAlgo.framework'
end
