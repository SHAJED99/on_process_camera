#
# iOS part of on_process_camera: video compression (OnVideoCompressor) with
# AVFoundation. Nothing extra is bundled.
#
Pod::Spec.new do |s|
  s.name             = 'on_process_camera'
  s.version          = '0.1.6'
  s.summary          = 'Video compression for on_process_camera.'
  s.description      = 'Shrinks recorded videos with AVAssetWriter (H.264).'
  s.homepage         = 'https://github.com/SHAJED99/on_process_camera'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'on_process_camera' => 'https://github.com/SHAJED99/on_process_camera' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.frameworks       = 'AVFoundation'
  s.platform         = :ios, '15.5'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
