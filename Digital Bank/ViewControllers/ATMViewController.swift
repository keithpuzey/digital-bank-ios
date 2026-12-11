import UIKit
import CoreLocation

class ATMViewController: UIViewController {

    @IBOutlet weak var GPSLocatior: UISwitch!
    @IBOutlet weak var IPLocator: UISwitch!
    @IBOutlet weak var ATMSearch: UISwitch!
  
    @IBOutlet weak var LocationOutputView: UIView!
    @IBOutlet weak var crash: UILabel!
    
   
    @IBOutlet weak var outputIPAddress: UILabel!
    // Location manager instance
    let locationManager = CLLocationManager()
    
    @IBOutlet weak var outputLabel: UILabel!
    
    @IBOutlet weak var outputIcon: UIImageView!
  
    

    override func viewDidLoad() {
        super.viewDidLoad()

        // Set up location manager
        locationManager.delegate = self
        locationManager.requestWhenInUseAuthorization()
       
        // By default, GPS Locator is on
        GPSLocatior.isOn = true
        IPLocator.isOn = false
        ATMSearch.isOn = false
  

        applyDigitalBankStyle()
 
 
        
        // Add actions for switch value changes
        GPSLocatior.addTarget(self, action: #selector(switchValueChanged), for: .valueChanged)
        IPLocator.addTarget(self, action: #selector(switchValueChanged), for: .valueChanged)
        ATMSearch.addTarget(self, action: #selector(switchValueChanged), for: .valueChanged)
    }

    
    
    @IBAction func LocationButton(_ sender: UIButton) {
        if GPSLocatior.isOn {
            print("GPS Clicked")
            outputLabel.text = "ATM Location - GPS"
            outputIcon.image = UIImage(systemName: "mappin.and.ellipse")

            // Request GPS location
               locationManager.requestLocation()
            
        } else if IPLocator.isOn {
           getIpAddress()
            outputLabel.text = "ATM Location - Network"
            outputIcon.image = UIImage(systemName: "scope")
            
        } else if ATMSearch.isOn {
            outputLabel.text = "ATM Location - Mock Service"
            outputIcon.image = UIImage(systemName: "magnifyingglass.circle.fill")?.withRenderingMode(.alwaysTemplate)
            
            DispatchQueue.main.async {
                 for subview in self.LocationOutputView.subviews {
                     subview.removeFromSuperview()
                      }
             }
            
            showCustomRequestDialog()
            
        }
    }

   
    @objc func switchValueChanged(sender: UISwitch) {
        // If a switch is turned on, turn off the others
        if sender.isOn {
            if sender == GPSLocatior {
    
                DispatchQueue.main.async {
                    for subview in self.LocationOutputView.subviews {
                        subview.removeFromSuperview()
                    }
                }
                IPLocator.isOn = false
                ATMSearch.isOn = false
                self.outputIPAddress.text = " "
                outputLabel.text = ""
                outputIcon.image = UIImage(named: "scope")
                
            } else if sender == IPLocator {
      
                DispatchQueue.main.async {
                    for subview in self.LocationOutputView.subviews {
                        subview.removeFromSuperview()
                    }
                }
                GPSLocatior.isOn = false
                ATMSearch.isOn = false
                self.outputIPAddress.text = " "
                outputLabel.text = ""
                outputIcon.image = UIImage(named: "scope")
                
            } else if sender == ATMSearch {
  
                DispatchQueue.main.async {
                    for subview in self.LocationOutputView.subviews {
                        subview.removeFromSuperview()
                    }
                }
                GPSLocatior.isOn = false
                outputLabel.text = ""
                self.outputIPAddress.text = " "
                outputIcon.image = UIImage(named: "scope")
                IPLocator.isOn = false
            }
        }
    }

    // MARK: - Digital Bank look and feel (matches the other tabs)

    private static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }
    private let dbBackground = ATMViewController.dynamic(light: 0xF4F6FB, dark: 0x07111F)
    private let dbSurface = ATMViewController.dynamic(light: 0xFFFFFF, dark: 0x0E1C31)
    private let dbPrimary = ATMViewController.dynamic(light: 0x1463FF, dark: 0x6A9BFF)
    private let dbOutline = ATMViewController.dynamic(light: 0xE5E9F2, dark: 0x22344F)

    private func applyDigitalBankStyle() {
        view.backgroundColor = dbBackground

        // The exit icon is not needed: the ATMs tab is part of the main tab bar.
        hideExitButton(in: view)

        for toggle in [GPSLocatior, IPLocator, ATMSearch] {
            toggle?.onTintColor = dbPrimary
        }

        LocationOutputView.backgroundColor = dbSurface
        LocationOutputView.layer.cornerRadius = 14
        LocationOutputView.layer.borderWidth = 1
        LocationOutputView.layer.borderColor = dbOutline.resolvedColor(with: traitCollection).cgColor
        LocationOutputView.layer.shadowOpacity = 0

        styleSubviews(of: view)
    }

    private func hideExitButton(in root: UIView) {
        for sub in root.subviews {
            if let button = sub as? UIButton,
               button.actions(forTarget: self, forControlEvent: .touchUpInside)?.contains("Logout:") == true {
                button.isHidden = true
            }
            hideExitButton(in: sub)
        }
    }

    private func styleSubviews(of root: UIView) {
        for sub in root.subviews where sub !== LocationOutputView {
            if let label = sub as? UILabel {
                label.textColor = .label
            } else if let imageView = sub as? UIImageView {
                imageView.tintColor = dbPrimary
            } else if let button = sub as? UIButton, !button.isHidden {
                var config = UIButton.Configuration.filled()
                config.title = button.configuration?.title ?? "Get Location"
                config.baseBackgroundColor = dbPrimary
                config.baseForegroundColor = .white
                config.cornerStyle = .fixed
                config.background.cornerRadius = 12
                button.configuration = config
            }
            styleSubviews(of: sub)
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        LocationOutputView?.layer.borderColor = dbOutline.resolvedColor(with: traitCollection).cgColor
    }

    @IBAction func Logout(_ sender: UIButton) {
        self.dismiss(animated: true, completion: nil)
    }
  

    
    

    private func callAPI(with apiUrl: String) {
        guard let url = URL(string: apiUrl) else { return }
        
        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            guard let self = self else { return }
            if let error = error {
                print("Error: \(error)")
                self.handleError(errorMessage: error.localizedDescription)
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode),
                  let data = data else {
                self.handleError(errorMessage: "Invalid response or data")
                return
            }
            
            // Process API response directly here
            self.processGPSApiResponse(data: data)
        }.resume()
    }
    
    func area51Location() {
        
        print("Area 51 Selected")
        self.crash.text = ""
    }


    /// Renders the result as an aligned "label  value" list (instead of space-padded text) inside a scrollable card.
    /// Callers still pass the same "Label: value" lines; blank lines separate multiple ATM results.
    func updateLocationOutputView(formattedInfo: String) {
        LocationOutputView.subviews.forEach { $0.removeFromSuperview() }

        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        LocationOutputView.addSubview(scroll)
        LocationOutputView.clipsToBounds = true

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: LocationOutputView.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: LocationOutputView.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: LocationOutputView.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: LocationOutputView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])

        var hasContent = false
        var pendingBreak = false
        for rawLine in formattedInfo.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if hasContent { pendingBreak = true }
                continue
            }
            if pendingBreak {
                let divider = UIView()
                divider.backgroundColor = dbOutline
                divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
                stack.addArrangedSubview(divider)
                stack.setCustomSpacing(12, after: stack.arrangedSubviews[stack.arrangedSubviews.count - 2])
                pendingBreak = false
            }
            hasContent = true

            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            let key = parts.first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? line
            let value = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : ""

            if parts.count == 1 || value.isEmpty {
                // Heading, e.g. "ATM Location:"
                let heading = UILabel()
                heading.text = parts.count == 1 ? line : key
                heading.font = UIFont.systemFont(ofSize: 15, weight: .bold)
                heading.textColor = dbPrimary
                stack.addArrangedSubview(heading)
                continue
            }

            let keyLabel = UILabel()
            keyLabel.text = key
            keyLabel.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
            keyLabel.textColor = .secondaryLabel
            keyLabel.setContentHuggingPriority(.required, for: .horizontal)
            keyLabel.widthAnchor.constraint(equalToConstant: 84).isActive = true

            let valueLabel = UILabel()
            valueLabel.text = value
            valueLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
            valueLabel.textColor = .label
            valueLabel.numberOfLines = 0

            let row = UIStackView(arrangedSubviews: [keyLabel, valueLabel])
            row.axis = .horizontal
            row.alignment = .firstBaseline
            row.spacing = 12
            stack.addArrangedSubview(row)
        }
    }

    func processGPSApiResponse(data: Data) {
        do {
            guard let gpsJsonResponse = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                  let gpsaddressObject = gpsJsonResponse["address"] as? [String: Any],
                  let gpscountry = gpsaddressObject["country"] as? String,
                  let gpspostcode = gpsaddressObject["postcode"] as? String,
                  let gpsstate = gpsaddressObject["state"] as? String,
                  let gpsroad = gpsaddressObject["road"] as? String else {
                self.handleError(errorMessage: "Error parsing GPS response")
                return
            }

            // Find the maximum length among all headers
            let maxHeaderLength = max("Road:".count, "State:".count, "Postcode:".count, "Country:".count)

            // Format the information with consistent spacing
            let formattedInfo = "\n" +
                "Road:".padding(toLength: maxHeaderLength, withPad: "   ", startingAt: 0) + "    \(gpsroad)\n" +
                "State:".padding(toLength: maxHeaderLength, withPad: "   ", startingAt: 0) + "     \(gpsstate)\n" +
                "Postcode:".padding(toLength: maxHeaderLength, withPad: " ", startingAt: 0) + "  \(gpspostcode)\n" +
                "Country:".padding(toLength: maxHeaderLength, withPad: "   ", startingAt: 0) + "  \(gpscountry)\n" +
                " \n"

            // Print the formattedInfo for review
            print("Formatted Info line221: \(formattedInfo)")

            // Update UI on the main thread
            DispatchQueue.main.async {
                self.updateLocationOutputView(formattedInfo: formattedInfo)
            }

        } catch {
            self.handleError(errorMessage: error.localizedDescription)
        }
    }

    

    private func handleAtmLocationNetworkClick() {
        // Placeholder for handling network location click
    }

    private func handleSearchByZipCodeClick() {
        // Placeholder for handling search by zip code click
    }

    private func processgpsApiResponse2(response: String) {
        guard let data = response.data(using: .utf8) else {
            handleError(errorMessage: "Invalid response data")
            return
        }
        
        do {
            // Parse JSON data
            let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
         
            print("JSON: \(json)")

            // Check if "address" key exists and is a dictionary
            guard let address = json?["address"] as? [String: Any] else {
                handleError(errorMessage: "Address not found or is not in the expected format")
                return
            }

            // Extract address components
            if let road = address["road"] as? String,
               let city = address["city"] as? String,
               let state = address["state"] as? String,
               let postcode = address["postcode"] as? String,
               let country = address["country"] as? String {

                // Define fixed padding between header and variable
                let fixedPadding = 10

                // Format the information with consistent spacing
                let formattedInfo = "\n" +
                    "Road:      \(road)\n" +
                    "State:     \(state)\n" +
                    "Postcode:  \(postcode)\n" +
                    "Country:   \(country)\n" +
                    " \n"
      
                // Print the formattedInfo for review
                print("Formatted Info line 280: \(formattedInfo)")
                
                // Update UI to display formatted address
                DispatchQueue.main.async {
                    self.updateLocationOutputView(formattedInfo: formattedInfo)
                }
            } else {
                handleError(errorMessage: "Address components not found")
            }
        } catch {
            handleError(errorMessage: "Error parsing JSON: \(error.localizedDescription)")
        }
    }


    private func handleError(errorMessage: String) {
        // Placeholder for handling errors
    }

    private func showCustomRequestDialog() {
        let alertController = UIAlertController(title: "Enter Zip Code", message: nil, preferredStyle: .alert)
        alertController.addTextField { textField in
            textField.placeholder = "Zip Code"
            textField.keyboardType = .numberPad
        }

        let confirmAction = UIAlertAction(title: "OK", style: .default) { [weak alertController] _ in
            guard let textField = alertController?.textFields?.first, let zipCode = textField.text else { return }
            self.performCustomRequest(zipCode)
        }
        let cancelAction = UIAlertAction(title: "Cancel", style: .cancel, handler: nil)

        alertController.addAction(confirmAction)
        alertController.addAction(cancelAction)

        present(alertController, animated: true, completion: nil)
    }



      private func performCustomRequest(_ zipCode: String) {
          let apiUrl = AppConst.MockUrl + "zip?zipcode=" + zipCode

          guard let url = URL(string: apiUrl) else { return }

          URLSession.shared.dataTask(with: url) { data, response, error in
              if let error = error {
                  print("Error: \(error)")
                  return
              }

              if let httpResponse = response as? HTTPURLResponse {
                  let statusCode = httpResponse.statusCode
                  if (400..<500).contains(statusCode) {
                      DispatchQueue.main.async {
                          let errorMessage = statusCode == 404 ? "Zip Code Not found" : "Service Unavailable"
                          let alertController = UIAlertController(title: "Mock Service Response Code", message: "\(errorMessage):\n\nResponse Code = \(statusCode)", preferredStyle: .alert)
                          let okAction = UIAlertAction(title: "OK", style: .default, handler: nil)
                          alertController.addAction(okAction)
                          self.present(alertController, animated: true, completion: nil)
                      }
                  } else if statusCode == 500 {
                      DispatchQueue.main.async {
                          let alertController = UIAlertController(title: "Mock Service Response Code", message: "Internal Server Error:\n\nResponse Code = \(statusCode)", preferredStyle: .alert)
                          let okAction = UIAlertAction(title: "OK", style: .default, handler: nil)
                          alertController.addAction(okAction)
                          self.present(alertController, animated: true, completion: nil)
                      }
                  } else if (200..<300).contains(statusCode), let data = data {
                      // Handle successful response
                      do {
                          guard let responseJSON = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                                let atms = responseJSON["atms"] as? [[String: Any]] else {
                              print("Invalid JSON format")
                              return
                          }
                          print("Number of ATM objects: \(atms.count)")
                          var formattedResponse = ""

                          for atm in atms {
                              if let atmLocation = atm["atmLocation"] as? [String: Any],
                                 let address = atmLocation["address"] as? [String: Any],
                                 let name = atmLocation["name"] as? String,
                                 let street = address["street"] as? String,
                                 let city = address["city"] as? String,
                                 let country = address["country"] as? String,
                                 let postalCode = address["postalCode"] as? String {
                                  
                                  // Build formatted information for this ATM location
                                  let zipFormattedInfo =
                                      "ATM Location: " + "\n" +
                                      "Name:             " + name + "\n" +
                                      "Street:           " + street + "\n" +
                                      "City:             " + city + "\n" +
                                      "Country:          " + country + "\n" +
                                      "Zip Code:        " + postalCode + "\n\n"

                                  // Append the formatted information to the formattedResponse variable
                                  formattedResponse += zipFormattedInfo
                              }
                          }

                          // Use the formatted response as needed, such as displaying in UI or logging
                          print("Formatted Response: \(formattedResponse)")
                          DispatchQueue.main.async {
                              self.updateLocationOutputView(formattedInfo: formattedResponse)
                          }
                      } catch {
                          print("Error parsing JSON: \(error)")
                      }
                  }
              }
          }.resume()
      }

    
func getIpAddress() {
            // URL for the IP address API
            let ipApiUrl = "https://api.seeip.org/jsonip"

            // Perform network request on a separate thread
            DispatchQueue.global().async {
                if let url = URL(string: ipApiUrl) {
                    do {
                        let data = try Data(contentsOf: url)
                        let ipAddress = try JSONDecoder().decode(IpAddress.self, from: data).ip

                        // Call the function to get details for IP address
                    
                        print("IP Address: \(ipAddress)")
                        
                        self.getDetailsForIpAddress(ipAddress)
                    } catch {
                        self.handleError(errorMessage: error.localizedDescription)
                    }
                } else {
                    self.handleError(errorMessage: "Invalid URL")
                }
            }
        }

    func getDetailsForIpAddress(_ ipAddress: String) {
        // URL for the second API
        let secondApiUrl = AppConst.MockUrl + "ip?ip=" + ipAddress
        print("Second API URL: \(secondApiUrl)")
        // Update UI on the main thread
        DispatchQueue.main.async {
        self.outputIPAddress.text = ipAddress
        }
        
        // Perform the second network request on a background thread
        DispatchQueue.global().async {
            guard let url = URL(string: secondApiUrl) else {
                self.handleError(errorMessage: "Invalid URL")
                return
            }

            do {
                let data = try Data(contentsOf: url)
                print("Second API Response: \(String(data: data, encoding: .utf8) ?? "")")
                self.processSecondApiResponse(data)

            } catch {
                print("Error fetching data from second API: \(error.localizedDescription)")
                self.handleError(errorMessage: error.localizedDescription)
            }
        }
    }

    func processSecondApiResponse(_ data: Data) {
        do {
            guard let jsonResponse = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
                self.handleError(errorMessage: "Error parsing second API response")
                return
            }

            guard let country = jsonResponse["country"] as? String,
                  let postcode = jsonResponse["zip"] as? String,
                  let state = jsonResponse["region"] as? String,
                  let lat = jsonResponse["lat"] as? Double, // Change to Double
                  let lon = jsonResponse["lon"] as? Double else { // Change to Double
                self.handleError(errorMessage: "Error extracting relevant information from second API response")
                return
            }

            // Third request to another API using the latitude and longitude

            let gpsApiUrl = AppConst.MockUrl + "gps?type=atm&lat=" + String(lat) + "&lon=" + String(lon)
            print("\(gpsApiUrl)")
            guard let gpsUrl = URL(string: gpsApiUrl) else {
                self.handleError(errorMessage: "Invalid GPS API URL")
                return
            }

            // Create a URLSession instance
            let session = URLSession.shared

            // Create a data task with the GPS URL
            let task = session.dataTask(with: gpsUrl) { (data, response, error) in
                // Check for errors
                if let error = error {
                    self.handleError(errorMessage: error.localizedDescription)
                    return
                }

                // Check for response and data
                guard let httpResponse = response as? HTTPURLResponse,
                      (200...299).contains(httpResponse.statusCode),
                      let data = data else {
                    self.handleError(errorMessage: "Invalid response or data")
                    return
                }

                // Process API response
                 self.processGPSApiResponse(data, country: country, postcode: postcode, state: state, lat: String(lat), lon: String(lon))
             }.resume()
        } catch {
            self.handleError(errorMessage: error.localizedDescription)
        }
    }

    func processGPSApiResponse(_ data: Data, country: String, postcode: String, state: String, lat: String, lon: String) {
        do {
            guard let gpsJsonResponse = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                  let gpsaddressObject = gpsJsonResponse["address"] as? [String: Any],
                  let gpscountry = gpsaddressObject["country"] as? String,
                  let gpspostcode = gpsaddressObject["postcode"] as? String,
                  let gpsstate = gpsaddressObject["state"] as? String,
                  let gpsroad = gpsaddressObject["road"] as? String else {
                self.handleError(errorMessage: "Error parsing GPS response")
                return
            }

            // Define fixed padding between header and variable
            let fixedPadding = 20

            // Format the information with consistent spacing
            let formattedInfo = "\n" +
                "Road:        \(gpsroad)\n" +
                "State:       \(gpsstate.padding(toLength: fixedPadding, withPad: " ", startingAt: 0))\n" +
                "Postcode:  \(gpspostcode.padding(toLength: fixedPadding, withPad: " ", startingAt: 0))\n" +
                "Country:     \(gpscountry.padding(toLength: fixedPadding, withPad: " ", startingAt: 0))\n"
              
            // Print the formattedInfo for review
            print("Formatted Info: \(formattedInfo)")

            // Update UI on the main thread
            DispatchQueue.main.async {
                self.updateLocationOutputView(formattedInfo: formattedInfo)
            }

        } catch {
            self.handleError(errorMessage: error.localizedDescription)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        // Add border to the tab bar
        self.tabBarController?.tabBar.layer.borderWidth = 0.5
        self.tabBarController?.tabBar.layer.borderColor = UIColor.lightGray.cgColor
    }
    

    // Function to pad the string to a specified length
    func pad(string: String, toLength length: Int) -> String {
        let paddedString = string.padding(toLength: length, withPad: " ", startingAt: 0)
        return paddedString
    }

    }

    // Model for decoding JSON response
    struct IpAddress: Decodable {
        let ip: String
    }
    


// MARK: - CLLocationManagerDelegate

extension ATMViewController: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // If location is updated successfully
        guard let location = locations.first else { return }
        let latitude = location.coordinate.latitude
        let longitude = location.coordinate.longitude
        print("Location updated: \(locations)")
        // Call API with the obtained coordinates
        let apiUrl = AppConst.MockUrl + "gps?type=atm&lat=\(latitude)&lon=\(longitude)"
        callAPI(with: apiUrl)
        
        // Define the latitude and longitude ranges for Area 51
        let minLatitude = 37.2098
        let maxLatitude = 37.2639
        let minLongitude = -115.8167
        let maxLongitude = -115.7814

        // Check if the location corresponds to the Area 51
        if latitude >= minLatitude && latitude <= maxLatitude && longitude >= minLongitude && longitude <= maxLongitude {
            // Call your specific function here for the Area 51 location
            area51Location()
        }

        // Stop location updates after the first successful update
        manager.stopUpdatingLocation()
        
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Handle location error
        print("Location error: \(error.localizedDescription)")
        
        if let clError = error as? CLError {
            switch clError.code {
            case .locationUnknown:
                print("Location error: Location unknown")
                self.handleError(errorMessage: "Unable to determine location. Please ensure that location services are enabled and try again.")
            default:
                print("Location error: \(clError.localizedDescription)")
                self.handleError(errorMessage: clError.localizedDescription)
            }
        } else {
            print("Location error: \(error.localizedDescription)")
            self.handleError(errorMessage: error.localizedDescription)
        }
    }

}
