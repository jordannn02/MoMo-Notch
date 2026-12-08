import XCTest
@testable import NotchCore
final class WideNotchCompatibilityAuditTests: XCTestCase {
  func testHistoricalWideNotchMatrix() {
    for (width,height) in [(1512.0,982.0),(1728.0,1117.0),(1280.0,832.0)] {
      for (notchWidth,notchHeight) in [(190.0,32.0),(185.0,38.0)] {
        for origin in [CGPoint.zero, CGPoint(x: -1728,y: 200)] {
          let screen = CGRect(origin: origin,size:CGSize(width:width,height:height))
          let side = (width-notchWidth)/2
          let geometry = NotchGeometry(screen: screen,topSafeInset:notchHeight,
            auxiliaryTopLeft:CGRect(x:screen.minX,y:screen.maxY-notchHeight,width:side,height:notchHeight),
            auxiliaryTopRight:CGRect(x:screen.midX+notchWidth/2,y:screen.maxY-notchHeight,width:side,height:notchHeight))
          XCTAssertFalse(geometry.usesFloatingNotchLayout)
          XCTAssertEqual(geometry.collapsedSize,CGSize(width:notchWidth,height:notchHeight))
          XCTAssertEqual(geometry.contentTopInset,notchHeight)
          XCTAssertEqual(geometry.collapsedVisualInset,0)
          let hit = OriginalLayoutPolicy.shellFrame(screen: screen, size: geometry.collapsedHitSize)
          XCTAssertEqual(hit.width, notchWidth + 48)
          XCTAssertTrue(hit.contains(CGPoint(x: screen.midX - notchWidth / 2 - 12, y: screen.maxY - 12)))
          XCTAssertTrue(hit.contains(CGPoint(x: screen.midX + notchWidth / 2 + 12, y: screen.maxY - 12)))
          for p in [0.0,0.25,0.5,0.75,1.0] {
            XCTAssertEqual(geometry.frame(progress:p).midX,screen.midX)
            XCTAssertEqual(geometry.frame(progress:p).maxY,screen.maxY)
          }
          let requested = OriginalLayoutPolicy.nookSize(screenWidth:width,notchWidth:notchWidth,
            notchHeight:notchHeight,hasNotch:true,media:true,pulse:true,timer:false,todos:false,tray:true,clipboard:true)
          XCTAssertEqual(requested.width,1024)
          XCTAssertEqual(requested.height,notchHeight+138)
          let fitted = OriginalLayoutPolicy.fitExpandedShell(requested,in:geometry.hostFrame().size,
            collapsedSize:geometry.collapsedSize,openingDamping:0.7)
          XCTAssertEqual(fitted,requested)
          let shell = OriginalLayoutPolicy.shellFrame(screen:screen,size:fitted)
          let dock = OriginalLayoutPolicy.dockFrame(shell:shell,count:6,labels:true)
          XCTAssertGreaterThanOrEqual(dock.minY,screen.minY)
          XCTAssertGreaterThanOrEqual(dock.minX,screen.minX)
          XCTAssertLessThanOrEqual(dock.maxX,screen.maxX)
        }
      }
    }
  }
}
