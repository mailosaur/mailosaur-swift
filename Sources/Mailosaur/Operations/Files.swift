//
//  Files.swift
//  Mailosaur
//
//  Created by Mailosaur on 20.01.2023.
//

import Foundation

/// Operations for downloading the raw content associated with a message — file attachments,
/// the full EML source of an email, and rendered email previews. Accessed via `client.files`.
public class Files {
    // Must be weak to prevent a retain cycle
    private weak var client: MailosaurClient?
    
    public init(client: MailosaurClient) {
        self.client = client
    }
    
    /// Downloads a single attachment.
    ///
    /// - Parameter id: The identifier for the required attachment.
    /// - Returns: A `Result` containing the attachment's binary content as `Data` on success, or an `Error` on failure.
    public func getAttachmentResult(id: String) async -> Result<Data, Error> {
        guard let client = self.client else { return .failure(MailosaurError.clientUninitialized) }
        return await client.performRequest(path: "api/files/attachments/\(id)", requestType: .data)
    }
    
    /// Downloads a single attachment.
    ///
    /// - Parameter id: The identifier for the required attachment.
    /// - Returns: The attachment's binary content as `Data`.
    public func getAttachment(id: String) async throws -> Data {
        let result = await self.getAttachmentResult(id: id)
        switch result {
        case .success(let value):
            return value
        case .failure(let error):
            throw error
        }
    }
    
    /// Downloads an EML file representing the specified email.
    ///
    /// - Parameter id: The identifier for the required message.
    /// - Returns: A `Result` containing the raw EML content of the email as `Data` on success, or an `Error` on failure.
    public func getEmailResult(id: String) async -> Result<Data, Error> {
        guard let client = self.client else { return .failure(MailosaurError.clientUninitialized) }
        return await client.performRequest(path: "api/files/email/\(id)", requestType: .data)
    }
    
    /// Downloads an EML file representing the specified email.
    ///
    /// - Parameter id: The identifier for the required message.
    /// - Returns: The raw EML content of the email as `Data`.
    public func getEmail(id: String) async throws -> Data {
        let result = await self.getEmailResult(id: id)
        switch result {
        case .success(let value):
            return value
        case .failure(let error):
            throw error
        }
    }
    
    /// Downloads a screenshot of your email rendered in a real email client. Simply supply
    /// the unique identifier for the required preview.
    ///
    /// - Parameter id: The identifier of the email preview to be downloaded.
    /// - Returns: A `Result` containing the preview screenshot image as `Data` on success, or an `Error` on failure (including a `MailosaurError.generic` if the preview is not generated within the time limit).
    public func getPreviewResult(id: String) async -> Result<Data, Error> {
        guard let client = self.client else { return .failure(MailosaurError.clientUninitialized) }
        
        let timeout = 120000 // milliseconds
        var pollCount = 0
        let startTime = Date.now
        
        while true {
            let result = await client.performRequest(path: "api/files/screenshots/\(id)", requestType: .data)
            
            switch result {
            case .success(let res):
                guard let httpResponse = res.1 else {
                    return .failure(MailosaurError.invalidResponse)
                }
                
                // Check if we got the data (200 OK)
                if httpResponse.statusCode == 200 {
                    guard let data = res.0 else {
                        return .failure(MailosaurError.invalidResponse)
                    }
                    return .success(data)
                }
                
                // If not 202 Accepted, something went wrong
                if httpResponse.statusCode != 202 {
                    return .failure(MailosaurError.serverError("Unexpected status code: \(httpResponse.statusCode)"))
                }
                
                let delay = MailosaurClient.pollDelay(header: httpResponse.value(forHTTPHeaderField: "x-ms-delay"), pollCount: pollCount)
                pollCount += 1

                if MailosaurClient.elapsedMilliseconds(since: startTime) + Double(delay) > Double(timeout) {
                    return .failure(MailosaurError.generic("An email preview was not generated in time. The email client may not be available, or the preview ID [\(id)] may be incorrect."))
                }

                await MailosaurClient.sleep(milliseconds: delay)
                
            case .failure(let error):
                return .failure(error)
            }
        }
    }
    
    /// Downloads a screenshot of your email rendered in a real email client. Simply supply
    /// the unique identifier for the required preview.
    ///
    /// - Parameter id: The identifier of the email preview to be downloaded.
    /// - Returns: The preview screenshot image as `Data`.
    /// - Throws: `MailosaurError.generic` if the preview is not generated within the time limit (mirrors the API `preview_timeout` condition).
    public func getPreview(id: String) async throws -> Data {
        let result = await self.getPreviewResult(id: id)
        switch result {
        case .success(let value):
            return value
        case .failure(let error):
            throw error
        }
    }
}
