---
layout: default
title: Troubleshooting
nav_order: 9
---

<link rel="stylesheet" href="custom.css">

# Troubleshooting
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

## Compensation Issues

### Diagonal Matrix Values ≠ 1.0
{: .label .label-red }

**Cause**: Poor single-stain control quality

**Solution**: 
- Check that controls have bright, positive populations
- Verify single-stain controls contain only one fluorophore
- Ensure controls use the same cell type as experimental samples
- Check PMT voltages are optimized for each channel

### Negative Spillover Values
{: .label .label-red }

**Cause**: Incorrect file assignment or poor controls

**Solution**:
- Verify file assignments match fluorophore channels correctly
- Check control quality - ensure clear positive/negative separation
- Remake controls with proper single-stain preparation
- Verify unstained control is truly unstained

### Spillover Levels >50%
{: .label .label-yellow }

**Cause**: Spectral overlap too high for reliable compensation

**Solution**:
- Consider different fluorophore combinations with less spectral overlap
- Use fluorophores with better spectral separation
- Optimize instrument settings (PMT voltages, laser powers)
- Consider using fewer colors in your panel

### High Negative Events After Compensation
{: .label .label-red }

**Cause**: Over-compensation

**Solution**:
- Reduce spillover values manually in matrix editor
- Check control quality and remake if necessary
- Verify compensation matrix diagonal values are close to 1.0
- Use median rather than mean calculations for spillover

## Gating Issues

### Slow Performance
{: .label .label-yellow }

**Cause**: Large dataset processing

**Solution**:
- Use Static mode for datasets >10,000 events
- Lower "Number of events to analyze" in the Data Upload & QC tab
- Close other browser tabs to free memory
- Use hexagon plots for better performance with large datasets

### Population Counts Not Updating
{: .label .label-blue }

**Cause**: Display refresh needed

**Solution**:
- Click "Refresh Display" to recalculate hierarchy
- Check that gates were properly saved
- Verify parent population selection is correct
- Clear browser cache if issues persist

### Can't See Populations Clearly
{: .label .label-yellow }

**Cause**: Inappropriate visualization settings

**Solution**:
- Try density hotspots or hexagon plots for better visualization
- Adjust point size and transparency settings
- Use appropriate color palettes for your data
- Check data transformation settings

### Gates Not Saving
{: .label .label-red }

**Cause**: Incomplete gating workflow

**Solution**:
- Ensure you click "Save Gate" after drawing each gate
- Check that population name is entered before saving
- Click "Cancel Gate" and draw the gate again. Do not reload the page: that deletes all gates

### Sub-gates Appearing Empty
{: .label .label-red }

**Cause**: Incorrect hierarchical setup

**Solution**:
- Check that parent population selection is correct
- Verify parent population contains sufficient events
- Ensure gate boundaries encompass intended cells
- Review gating hierarchy structure

## File Format Issues

### Channels Not Detected
{: .label .label-red }

**Cause**: Non-standard channel naming

**Solution**:
- Ensure FCS files use standard naming conventions (FL1-A, FITC-A, etc.)
- Check parameter descriptions in FCS files
- Verify channel names don't contain special characters
- Use FCS files directly from flow cytometer when possible

### Import Failures
{: .label .label-red }

**Cause**: Corrupted files or invalid format

**Solution**:
- Verify FCS files contain actual flow cytometry data
- Check file size isn't corrupted (partial downloads)
- Try re-exporting files from original software
- Ensure files aren't password-protected or encrypted

### Missing Marker Information
{: .label .label-yellow }

**Cause**: Incomplete FCS file metadata

**Solution**:
- Check parameter descriptions in original software
- Use marker renaming feature to add biological names
- Verify acquisition software properly saved marker information
- Manually map technical names to biological markers

## Performance Issues

### Slow Processing
{: .label .label-yellow }

**Cause**: Computational limitations

**Solution**:
- Reduce number of events analyzed or use sampling
- Enable Barnes-Hut approximation for t-SNE
- Use UMAP instead of t-SNE for large datasets
- Process data in smaller batches

### Browser Freezing
{: .label .label-red }

**Cause**: Memory limitations

**Solution**:
- Plot fewer events, or make plots smaller in Settings
- Close other browser tabs and applications
- Restart browser and try again
- Use a computer with more RAM for large datasets

### Out of Memory Errors
{: .label .label-red }

**Cause**: Insufficient system resources

**Solution**:
- Reduce file size through event sampling
- Process files individually rather than in batches
- Use a computer with more memory (see [System requirements](getting-started.html#system-requirements))
- Lower `CYTOGATER_WORKERS` if you run CytoGateR yourself: each worker keeps its own copy of the data

## Analysis Issues

### Clustering Results Don't Make Biological Sense
{: .label .label-yellow }

**Cause**: Inappropriate algorithm or parameters

**Solution**:
- Try different clustering methods (K-means vs. FlowSOM vs. DBSCAN)
- Adjust clustering parameters (epsilon, cluster numbers)
- Check data preprocessing and transformation
- Validate with manual gating approaches

### Populations Not Separating Well
{: .label .label-yellow }

**Cause**: Poor data quality or transformation

**Solution**:
- Check compensation quality first
- Adjust transformation cofactors
- Try different dimensionality reduction methods
- Verify marker panel is appropriate for populations of interest

### Inconsistent Results Between Runs
{: .label .label-blue }

**Cause**: Something in the input or settings changed. Random seeds are fixed, so the same file, settings and
version give the same result

**Solution**:
- Compare the number of events, markers, cofactor and chosen population
- Check which compensation matrix was used (box 02)
- Check that the CytoGateR version is the same

## Data Quality Issues

### High Background/Noise
{: .label .label-yellow }

**Cause**: Poor sample preparation or acquisition

**Solution**:
- Check sample preparation protocols
- Verify antibody titrations are optimal
- Review acquisition settings (PMT voltages)
- Use proper controls to identify background

### Poor Signal-to-Noise Ratio
{: .label .label-yellow }

**Cause**: Suboptimal staining or acquisition

**Solution**:
- Optimize antibody concentrations
- Check antibody storage and handling
- Verify cell viability and preparation
- Adjust PMT voltages for better signal

### Batch Effects Between Experiments
{: .label .label-blue }

**Cause**: Technical variation between runs

**Solution**:
- Use consistent protocols across experiments
- Include control samples in each batch
- Monitor instrument performance over time
- Use gaussNorm in the Analysis tab to align samples to a reference

---

## Getting Help

### When to Contact Support
{: .label .label-green }

- Persistent software crashes or errors
- Features not working as documented
- Questions about analysis interpretation
- Requests for new features or improvements

Open an [issue on GitHub](https://github.com/Helmy-Lab/CytoGateR/issues). Do not attach patient data.

### Information to Include
{: .label .label-blue }

When reporting issues, please include:
- Browser type and version
- Operating system
- File format and approximate size
- Steps taken before the issue occurred
- Error messages (if any)
- Screenshots of the problem

### Self-Help Resources
{: .label .label-purple }

- **Documentation**: Review relevant sections for your analysis type
- **FAQ**: Check frequently asked questions for common issues
- **Literature**: Consult flow cytometry analysis papers for methodological guidance
- **Community**: Engage with other flow cytometry researchers for advice

### Best Practices for Avoiding Issues
{: .label .label-green }

- **Start simple**: Begin with basic analysis before advanced features
- **Test with controls**: Use known samples to validate your approach
- **Save progress**: Download intermediate results and note your settings
- **Document workflow**: Keep notes on successful parameter combinations
- **Regular updates**: Keep browser updated for best performance

---

## Emergency Troubleshooting

### Application Won't Load
{: .label .label-red }

1. **Clear browser cache** and cookies
2. **Disable browser extensions** temporarily
3. **Try incognito/private browsing** mode
4. **Switch to a different browser**
5. **Check internet connection** stability
6. **On the public web app**, a 503 error means that the server is turned off, and 502 or 504 that it is starting
7. **On your own computer**, read the message in the R console. If a package is missing, the app names it:
   run `Rscript install_packages.R`

### Data Lost During Analysis
{: .label .label-red }

CytoGateR saves nothing automatically, so an analysis that was not downloaded cannot be recovered.

1. **Check your downloads** folder for files you exported
2. **Upload the original files** again and repeat the analysis with the same settings. The result will be
   the same
3. **Next time**, download the processed data and the spillover matrix as you go

### Analysis Produces Unexpected Results
{: .label .label-yellow }

1. **Verify input data** quality and format
2. **Check preprocessing** parameters
3. **Compare with manual analysis** methods
4. **Try different algorithms** for validation
5. **Consult literature** for expected results

### Performance Extremely Slow
{: .label .label-yellow }

1. **Reduce dataset size** immediately
2. **Close unnecessary applications**
3. **On the public web app**, try later: all visitors share one machine
4. **Run it on a larger machine** (see [Running on an AWS VM](aws-vm.html))
5. **Break analysis into smaller steps**